# $env.PATH = (
#     $env.PATH
#     | split row (char esep)
#     | prepend '.local/bin'
#     | prepend $"($env.HOME)/scripts"
# )

$env.PATH = (
    $env.PATH
    | split row (char esep)
    | prepend '~/.cargo/bin' # rust
    | prepend '~/.local/bin' # local binaries
)

$env.EDITOR = 'nvim'
# $env.RANDOM = (random int ..32767)
$env.MANPAGER = 'nvim +Man!'
# $env.PAGER = 'moar --no-statusbar'
# $env.GITHUB_TOKEN = (pass show github/token)


# fnm support on cd
# if not (which fnm | is-empty) {
#   ^fnm env --json | from json | load-env
#   # Checking `Path` for Windows
#   let path = if 'Path' in $env { $env.Path } else { $env.PATH }
#   let node_path = if (sys).host.name == 'Windows' {
#     $"($env.FNM_MULTISHELL_PATH)"
#   } else {
#     $"($env.FNM_MULTISHELL_PATH)/bin"
#   }
#   $env.PATH = ($path | prepend [ $node_path ])
# }

# --------------------------------END OF FILE--------------------------------- #

# External sources

# zoxide init nushell | str replace "def-env" "def --env" --all | save -f ~/.zoxide.nu
zoxide init nushell | save -f ~/.zoxide.nu
do {
    let generated_aliases = $"($nu.default-config-dir)/bash-aliases.nu"
    let sources = [~/.bash_aliases $"($nu.default-config-dir)/.aliasignore"]
    let newest = $sources | path expand | where {|file| $file | path exists } | each {|file| ls -D $file | get 0.modified } | math max
    if not ($generated_aliases | path exists) or $newest > (ls -D $generated_aliases | get 0.modified) {
        nuit ~/.bash_aliases -o $generated_aliases | ignore
    }
}
