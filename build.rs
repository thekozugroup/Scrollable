fn main() {
    #[cfg(target_os = "macos")]
    {
        println!("cargo:rerun-if-changed=src/color_thumbnail.c");
        cc::Build::new()
            .file("src/color_thumbnail.c")
            .compile("scrollable_color_thumbnail");
        println!("cargo:rerun-if-changed=src/source_url.m");
        cc::Build::new()
            .file("src/source_url.m")
            .flag("-fobjc-arc")
            .compile("scrollable_source_url");
        for framework in ["CoreFoundation", "CoreGraphics", "Foundation", "ImageIO"] {
            println!("cargo:rustc-link-lib=framework={framework}");
        }
    }
}
