fn main() {
    #[cfg(target_os = "macos")]
    {
        println!("cargo:rerun-if-changed=src/color_thumbnail.c");
        cc::Build::new()
            .file("src/color_thumbnail.c")
            .compile("scrollable_color_thumbnail");
        for framework in ["CoreFoundation", "CoreGraphics", "ImageIO"] {
            println!("cargo:rustc-link-lib=framework={framework}");
        }
    }
}
