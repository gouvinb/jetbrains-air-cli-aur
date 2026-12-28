#!/usr/bin/env nu

def "path is_file" []: oneof<string, list<string>> -> oneof<bool, list<bool>> {
    if ($in | describe --no-collect) == "string" {
        ($in | path exists) and ($in | path type) == 'file'
    } else {
        $in | each {|in_path|
            ($in_path | path exists) and ($in_path | path type) == 'file'
        }
    }
}

def check_external_commands [] {
    ['namcap' 'makepkg' 'updpkgsums'] | filter {|cmd|
        which $cmd | is-empty
    }
}

def check_critical_files_missings [] {
    ['PKGBUILD' 'LICENSE' '.SRCINFO'] | filter {|file|
        ($file | path exists) == false
    }
}

def check_critical_files_type_wrong [] {
    ['PKGBUILD' 'LICENSE' '.SRCINFO'] | filter {|file|
        $file | path exists
    } | filter {|file|
        ($file | path is_file) == false
    }
}

def license_sha256 [srcinfo: string] {
    let lines = $srcinfo | lines | each {|l| $l | str trim }
    let sources = (
        $lines
        | where {|l| $l starts-with 'source = ' }
        | each {|l| $l | str replace 'source = ' '' }
    )
    let sums = (
        $lines
        | where {|l| $l starts-with 'sha256sums = ' }
        | each {|l| $l | str replace 'sha256sums = ' '' }
    )
    let hits = (
        $sources
        | enumerate
        | where {|e| $e.item == 'LICENSE' or ($e.item starts-with 'LICENSE::') }
    )
    if ($hits | is-empty) { return '' }
    $sums | get -o ($hits | first | get index) | default ''
}

def main [] {
    let repo_result = (^git rev-parse --show-toplevel | complete)
    if $repo_result.exit_code != 0 {
        error make -u {msg: $repo_result.stderr, code: $repo_result.exit_code}
    }
    let repo_root = $repo_result.stdout | str trim
    cd $repo_root

    let tmp_result = (^mktemp -d | complete)
    if $tmp_result.exit_code != 0 {
        error make -u {msg: $tmp_result.stderr, code: $tmp_result.exit_code}
    }
    let tmp_dir = $tmp_result.stdout | str trim

    mut failed = false

    let missing_commands = (check_external_commands)
    if ($missing_commands | is-empty) {
        print 'External commands: ok'
    } else {
        print --stderr ([
            'External commands missing:'
            ...($missing_commands | each { $"- ($in)"})
        ] | str join "\n")
        $failed = true
    }

    let missing_files = (check_critical_files_missings)
    if ($missing_files | is-empty) {
        print 'Missing files: nothing'
    } else {
        print --stderr ([
            'Missing files:'
            ...($missing_files | each { $"- ($in)"})
        ] | str join "\n")
        $failed = true
    }
    let wrong_type_files = (check_critical_files_type_wrong)
    if ($wrong_type_files | is-empty) {
        print 'Wrong file types: nothing'
    } else {
        print --stderr ([
            'Wrong file types:'
            ...($wrong_type_files | each { $"- ($in | path type): ($in)"})
        ] | str join "\n")
        $failed = true
    }

    mut extra_files = []
    let forbidden_pattern = '\.(tar\.(gz|zst|xz)|zip|sig)$|^(pkg|src)/'
    let tracked_files_result = (^git ls-files | complete)
    if $tracked_files_result.exit_code != 0 {
        error make -u {msg: $tracked_files_result.stderr, code: $tracked_files_result.exit_code}
    } else {
        for file in ($tracked_files_result.stdout | lines) {
            if ($file | find --regex $forbidden_pattern | is-not-empty) {
                $extra_files = ($extra_files | append $file)
            }
        }
    }

    if ($extra_files | is-empty) {
        print 'Extra files: nothing'
    } else {
        print --stderr ([
            'Extra files (Git tracked):'
            ...($extra_files | each { $"- ($in | path type): ($in)"})
        ] | str join "\n")
        $failed = true
    }

    mut outdated_files = []
    mut content_checks_complete = false
    mut srcinfo_diff = ''
    mut license_diff = ''
    mut expected_license_sum = ''
    mut actual_license_sum = ''
    let expected_srcinfo = $tmp_dir | path join 'SRCINFO.expected'
    let actual_hash_file = $tmp_dir | path join 'LICENSE.actual.sha256'
    let expected_hash_file = $tmp_dir | path join 'LICENSE.expected.sha256'
    let pkgbuild_exists = 'PKGBUILD' | path is_file
    let srcinfo_exists = '.SRCINFO' | path is_file
    let license_exists = 'LICENSE' | path is_file
    let makepkg_available = which makepkg | is-not-empty

    if $pkgbuild_exists and $makepkg_available {
        let srcinfo_result = (^makepkg --printsrcinfo | complete)
        if $srcinfo_result.exit_code != 0 {
            error make -u {msg: $srcinfo_result.stderr, code: $srcinfo_result.exit_code}
        } else {
            $srcinfo_result.stdout | save --force $expected_srcinfo

            if $srcinfo_exists {
                let current_srcinfo = (open --raw '.SRCINFO')
                let expected_srcinfo_content = (open --raw $expected_srcinfo)
                if $current_srcinfo != $expected_srcinfo_content {
                    $outdated_files = ($outdated_files | append '.SRCINFO')
                    let diff_result = (
                        ^diff -u --label '.SRCINFO (actual)' --label '.SRCINFO (expected)' '.SRCINFO' $expected_srcinfo
                        | complete
                    )
                    $srcinfo_diff = $diff_result.stdout
                }
            }

            if $license_exists {
                $expected_license_sum = (license_sha256 (open --raw $expected_srcinfo))
                let actual_hash_result = (^sha256sum LICENSE | complete)
                if $actual_hash_result.exit_code == 0 {
                    $actual_license_sum = (
                        $actual_hash_result.stdout
                        | str trim
                        | split row ' '
                        | get 0
                    )
                }

                if $expected_license_sum == '' {
                    print --stderr 'LICENSE file: SHA-256 sum not found in PKGBUILD.'
                    $failed = true
                } else if $actual_license_sum != $expected_license_sum {
                    $outdated_files = ($outdated_files | append 'LICENSE')
                    $"($actual_license_sum)  LICENSE\n" | save --force $actual_hash_file
                    $"($expected_license_sum)  LICENSE\n" | save --force $expected_hash_file
                    let diff_result = (
                        ^diff -u --label 'LICENSE.sha256 (actual)' --label 'LICENSE.sha256 (expected)' $actual_hash_file $expected_hash_file
                        | complete
                    )
                    $license_diff = $diff_result.stdout
                }
            }

            if $srcinfo_exists and $license_exists and ($expected_license_sum != '') {
                $content_checks_complete = true
            }
        }
    }

    if ($outdated_files | is-not-empty) {
        let srcinfo_diff_formatted = $srcinfo_diff | lines | each {|line| $"  ($line)"}
        let license_diff_formatted = $license_diff | lines | each {|line| $"  ($line)"}
        print --stderr ([
            'Outdated files:'
            ...($outdated_files | each {
                let diff = (if $in == '.SRCINFO' {
                    $srcinfo_diff_formatted
                } else {
                    $license_diff_formatted
                })

                $"- ($in | path type): ($in)\n($diff)"
            })
        ] | str join "\n")
        $failed = true
    } else if $content_checks_complete {
        print 'Outdated files: nothing.'
    } else {
        print 'Outdated files: not ended.'
    }

    rm -r -f $tmp_dir

    if $failed {
        error make -u {msg: "Pre commit hook failed.", code: 1}
    } else {
        print 'Pre commit hook ok.'
    }
}
