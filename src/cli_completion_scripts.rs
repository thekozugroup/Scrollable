use std::collections::{BTreeMap, BTreeSet};
use std::fmt::Write;

#[derive(Default)]
struct Candidates<'a> {
    children: BTreeSet<&'a str>,
    options: BTreeSet<&'a str>,
}

pub(super) fn render(shell: &str, commands: &[(&str, &str)]) -> String {
    let mut paths = BTreeMap::<String, Candidates<'_>>::new();
    paths.entry(String::new()).or_default();
    for &(path, usage) in commands {
        let (parent, name) = path.rsplit_once(' ').unwrap_or(("", path));
        if !parent.is_empty() {
            paths
                .entry(String::new())
                .or_default()
                .children
                .insert(parent);
        }
        paths
            .entry(parent.into())
            .or_default()
            .children
            .insert(name);
        let options = usage
            .split(|ch: char| !(ch.is_ascii_alphanumeric() || matches!(ch, '-' | '_')))
            .filter(|word| {
                word.strip_prefix("--")
                    .is_some_and(|name| name.starts_with(|ch: char| ch.is_ascii_alphanumeric()))
                    || (word.len() == 2
                        && word.starts_with('-')
                        && word.as_bytes()[1].is_ascii_alphanumeric())
            });
        paths
            .entry(path.into())
            .or_default()
            .options
            .extend(options);
    }

    if shell == "fish" {
        let mut script = String::from(FISH_HEADER);
        for (path, candidates) in paths {
            let is_group = !candidates.children.is_empty();
            if is_group {
                let children = candidates
                    .children
                    .into_iter()
                    .collect::<Vec<_>>()
                    .join(" ");
                writeln!(
                    script,
                    "complete -c scrollable -n \"__scrollable_at '{path}' children\" -a '{children}'"
                )
                .unwrap();
            }
            let position = if is_group { "children" } else { "options" };
            for option in candidates.options {
                let (flag, name) = option
                    .strip_prefix("--")
                    .map_or(("-s", &option[1..]), |name| ("-l", name));
                writeln!(
                    script,
                    "complete -c scrollable -n \"__scrollable_at '{path}' {position}\" {flag} '{name}'"
                )
                .unwrap();
            }
        }
        return script;
    }

    let (header, footer) = match shell {
        "bash" => (BASH_HEADER, BASH_FOOTER),
        "zsh" => (ZSH_HEADER, ZSH_FOOTER),
        _ => return String::new(),
    };
    let mut script = String::from(header);
    // Try the full path before falling back to a one-word command.
    for (path, candidates) in paths.iter().rev() {
        let pattern = if path.is_empty() {
            "' '".into()
        } else if path.contains(' ') {
            format!("'{path}'")
        } else {
            format!("'{path} '*")
        };
        let options = candidates
            .options
            .iter()
            .copied()
            .collect::<Vec<_>>()
            .join(" ");
        let children = candidates
            .children
            .iter()
            .copied()
            .collect::<Vec<_>>()
            .join(" ");
        writeln!(
            script,
            "        {pattern}) options='{options}'; children='{children}' ;;"
        )
        .unwrap();
    }
    script.push_str(footer);
    script
}

const BASH_HEADER: &str = r#"_scrollable() {
    local candidate first='' second='' options='' children='' cur i
    COMPREPLY=()
    for ((i = 1; i < COMP_CWORD; i++)); do
        [[ ${COMP_WORDS[i]} == -- ]] && return 0
    done
    cur=${COMP_WORDS[COMP_CWORD]}
    (( COMP_CWORD > 1 )) && first=${COMP_WORDS[1]}
    (( COMP_CWORD > 2 )) && second=${COMP_WORDS[2]}
    case "$first $second" in
"#;

const BASH_FOOTER: &str = r#"    esac
    (( COMP_CWORD > 2 )) && children=''
    [[ $cur == -* ]] && children=''
    while IFS= read -r candidate; do
        COMPREPLY+=("$candidate")
    done < <(compgen -W "$children $options" -- "$cur")
}
complete -F _scrollable scrollable
"#;

const ZSH_HEADER: &str = r#"#compdef scrollable
_scrollable() {
    local first='' second='' options='' children='' i
    for ((i = 2; i < CURRENT; i++)); do
        [[ ${words[i]} == -- ]] && return 0
    done
    (( CURRENT > 2 )) && first=${words[2]}
    (( CURRENT > 3 )) && second=${words[3]}
    case "$first $second" in
"#;

const ZSH_FOOTER: &str = r#"    esac
    (( CURRENT > 3 )) && children=''
    [[ $PREFIX == -* ]] && children=''
    compadd -- ${=children} ${=options}
}
if [[ $zsh_eval_context == *:file ]]; then
    compdef _scrollable scrollable
else
    _scrollable "$@"
fi
"#;

const FISH_HEADER: &str = r#"function __scrollable_at
    set -l tokens (commandline -opc)
    contains -- -- $tokens; and return 1
    set -e tokens[1]
    set -l depth 0
    if test -n "$argv[1]"
        set depth (count (string split ' ' -- "$argv[1]"))
    end
    test (count $tokens) -ge $depth; or return 1
    if test "$argv[2]" = children; or test $depth -eq 0
        test (count $tokens) -eq $depth; or return 1
    end
    test $depth -eq 0; and return 0
    test "x"(string join ' ' -- $tokens[1..$depth] | string collect -a) = "x$argv[1]"
end
complete -c scrollable -f
"#;
