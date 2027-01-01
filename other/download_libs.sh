#!/bin/bash
location="https://iina.io/dylibs/1.3.0/x86_64"
IFS=$'\n' read -r -d '' -a files < <(curl "${location}/filelist.txt" && printf '\0')
mkdir -p deps/lib
for file in "${files[@]}"
do
  set -x
  curl -sSf "${location}/${file}" > deps/lib/$file
  { set +x; } 2>/dev/null
done
