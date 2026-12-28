#!/usr/bin/env nu

const current_file = (path self)
const TERMS_URL = "https://www.jetbrains.com/legal/docs/terms/jetbrains-ai-platform/jetbrains-ai-platform.docx"
const VERSION_URL = "https://download.jetbrains.com/air-cli/stable/version.txt"

# Extract text from docx and write LICENSE
def update_licence [] {
    let tmp_docx = (^mktemp --suffix=.docx | str trim)

    print "Download licence..."
    http get $TERMS_URL | save --force $tmp_docx --raw

    ^file $tmp_docx

    ^python3 $"($current_file | path dirname)/extract_license.py" $tmp_docx

    rm -f $tmp_docx
}

def update_version [] {
    let PKGBUILD_content = (open --raw PKGBUILD)
    let local_ver = (
        $PKGBUILD_content
        | lines
        | where {|l| $l starts-with 'pkgver=' }
        | first
        | str replace 'pkgver=' ''
        | str trim
    )
    let remote_ver = http get $VERSION_URL | str trim | str replace --regex '^v' ''
    if not ($remote_ver =~ '^\d+(\.\d+)+$') {
        error make {msg: $"Invalid remote version: ($remote_ver)"}
    }

    if $remote_ver != $local_ver {
        print $"New version available : ($local_ver) -> ($remote_ver)"
        (
            $PKGBUILD_content
            | str replace --regex '(?m)^pkgver=.*$' $"pkgver=($remote_ver)"
            | str replace --regex '(?m)^pkgrel=.*$' 'pkgrel=1'
            | save --force PKGBUILD
        )
    } else {
        print $"Version already up-to-date ($local_ver)"
    }
}

def main [--install, --clean] {
    if (which updpkgsums | is-empty) {
        error make -u {msg: "`updpkgsums` not found in path.", help: "Run `pacman -S pacman-contrib` with correct permission for intall it."}
    }
    if (which makepkg | is-empty) {
        error make -u {msg: "`makepkg` not found in path.", help: "Check Arch wiki and good luck"}
    }
    if (which namcap | is-empty) {
        error make -u {msg: "`namcap` not found in path.", help: "Run `pacman -S namcap` with correct permission for intall it."}
    }
    cd $"($current_file | path dirname)/.."

    update_licence
    update_version

    # Build and install package
    ^updpkgsums
    ^makepkg --printsrcinfo | save --force .SRCINFO
    if (which namcap | is-not-empty) {
        print "namcap check..."
        ^namcap PKGBUILD
    }

    if $install {
        ^makepkg -si --clean
    }
    if $clean {
        ./scripts/clean.nu
    }
}
