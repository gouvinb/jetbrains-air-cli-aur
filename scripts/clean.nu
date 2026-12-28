#!/usr/bin/env nu

const current_file = (path self)

def main [] {
    cd $"($current_file | path dirname)/.."
    pwd

    rm -rfv src pkg air-cli_*_linux_*.tar.gz jetbrains-air-cli-bin-*-*-*.pkg.tar.zst
}
