def run_with_secret [name: string, item: string, command: string, args: list] {
  let current = $env | get -o $name | default ""
  let secret = if ($current | is-empty) {
    do { ^rbw get $item } | complete | get stdout | str trim
  } else {
    $current
  }

  with-env { $name: $secret } { ^$command ...$args }
}

def --wrapped pi [...args] {
  run_with_secret SYNTHETIC_API_KEY "synthetic.new api-key" pi $args
}

def --wrapped hax [...args] {
  run_with_secret SYNTHETIC_API_KEY "synthetic.new api-key" hax $args
}

def --wrapped newsboat [...args] {
  run_with_secret MINI_FLUX_TOKEN "miniflux pika-token-1" newsboat $args
}
