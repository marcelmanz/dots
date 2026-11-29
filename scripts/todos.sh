#!/usr/bin/env bash

# -----------------------------------------------------------------------------#
# Usage: ./script.sh [-i]
#   -i       Ignore local TODO.md and always use the daily notes
#   offset   0 (default) = today, -1 = yesterday, -2 = two days ago,
# -----------------------------------------------------------------------------#

ignore_local=0
cmd="nvim"
offset=0
for arg in "$@"; do
  if [[ $arg =~ ^-[0-9]+$ ]]; then
    offset=$arg
    shift
    break
  fi
done

while getopts ":i:w" opt; do
  case $opt in
  i)
    ignore_local=1
    ;;
  w)
    use_viewer=1
    ;;
  \?)
    echo "Invalid option: -$OPTARG" >&2
    exit 1
    ;;
  esac
done
shift $((OPTIND - 1))

if ! [[ $offset =~ ^-?[0-9]+$ ]]; then
  echo "Offset must be an integer" >&2
  exit 1
fi

if [[ $use_viewer -eq 1 ]]; then
  cmd="glow"
fi

last_opened_repo_todo() {
  local repo_root file
  repo_root=$(git rev-parse --show-toplevel 2>/dev/null) || return
  nvim --headless -u NONE \
    -c 'lua for _, f in ipairs(vim.v.oldfiles) do io.write(f, "\n") end' \
    -c 'set shada=' -c q 2>/dev/null |
    while IFS= read -r file; do
      if [[ $file == "$repo_root"/* && ${file,,} == */todo.md && -f $file ]]; then
        echo "$file"
        break
      fi
    done
}

# 1) If not ignoring, open the repo TODO.md last opened in nvim, or the one in cwd
if [[ $ignore_local -eq 0 ]]; then
  todo_file=$(last_opened_repo_todo)
  if [[ -z $todo_file && -f "./TODO.md" ]]; then
    todo_file="./TODO.md"
  elif [[ -z $todo_file && -f "./todo.md" ]]; then
    todo_file="./todo.md"
  fi
  if [[ -n $todo_file ]]; then
    $cmd "$todo_file"
    exit 0
  fi
fi

cd ~/notes/ || exit 1

current_date=$(date +'%Y-%m-%d')
current_date_todo="TODO:$current_date.md"
previous_date=$(date -d "yesterday" +'%Y-%m-%d')
previous_date_todo="TODO:$previous_date.md"

for todo_file in TODO:[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9].md; do
  [[ -f $todo_file && $todo_file != "$current_date_todo" ]] || continue
  awk '!/^[[:space:]]*$/ && !/^# TODO:/ && !/^\[\[.*\]\][[:space:]]*$/ && !/^-[[:space:]]*(\[ ?\])?[[:space:]]*$/ { found = 1; exit } END { exit found }' "$todo_file" &&
    rm -- "$todo_file"
done

if ((offset != 0)); then
  mapfile -t todo_files < <(ls -1 TODO:[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9].md 2>/dev/null | sort -r)
  index=$((-offset))
  if [[ $index -ge ${#todo_files[@]} ]]; then
    echo "No TODO at that offset" >&2
    exit 1
  fi
  $cmd "${todo_files[$index]}"
  cd - >/dev/null 2>&1
  exit 0
fi

if [[ ! -f $current_date_todo ]]; then
  template=$(mktemp)
  {
    echo "# TODO: $(date +'%Y-%m-%d')"
    echo
    if [[ -f $previous_date_todo ]]; then
      # link to yesterday's TODO
      echo "[[TODO:$previous_date]]"
      echo
    fi
    echo "- [ ] "
  } >"$template"

  if [[ $cmd == "nvim" ]]; then
    nvim -c "0read $template" -c "\$d" "$current_date_todo"
  else
    $cmd "$template"
  fi
  rm -f "$template"
  cd - >/dev/null 2>&1
  exit 0
fi

$cmd "$current_date_todo"

cd - >/dev/null 2>&1 || exit
