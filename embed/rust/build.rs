//! Links `libycode`, from `$YCODE_LIB_DIR` or this repository's `build/`.
use std::path::PathBuf;

fn main() {
    println!("cargo:rerun-if-env-changed=YCODE_LIB_DIR");
    let dir = std::env::var_os("YCODE_LIB_DIR").map_or_else(
        || PathBuf::from(std::env::var_os("CARGO_MANIFEST_DIR").expect("cargo sets it")).join("../../build"),
        PathBuf::from,
    );
    println!("cargo:rustc-link-search=native={}", dir.display());
    println!("cargo:rustc-link-lib=dylib=ycode");
    // For this crate's own tests; an app sets its own search path.
    println!("cargo:rustc-link-arg=-Wl,-rpath,{}", dir.display());
}
