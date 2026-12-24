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

# --------------------------------END OF FILE--------------------------------- #

# External sources

# zoxide init nushell | str replace "def-env" "def --env" --all | save -f ~/.zoxide.nu
zoxide init nushell | save -f ~/.zoxide.nu
nuit ~/.bash_aliases -o $"($nu.default-config-dir)/bash-aliases.nu" | ignore
