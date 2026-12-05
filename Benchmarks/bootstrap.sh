#!/bin/sh
set -eu

cd "$(dirname "$0")"

yyjson_commit=be9bd74bb3c96e00006c2075c330a6b8b90123dc
yyjson_archive="https://github.com/ibireme/yyjson/archive/$yyjson_commit.tar.gz"
data_url="https://raw.githubusercontent.com/simdjson/simdjson-data/master/jsonexamples"

mkdir -p Upstream Sources/CYYJSON/include Data

if [ ! -f "Upstream/yyjson-$yyjson_commit/src/yyjson.c" ]; then
    curl -fsSL "$yyjson_archive" | tar -xz -C Upstream
fi
cp "Upstream/yyjson-$yyjson_commit/src/yyjson.c" Sources/CYYJSON/yyjson.c
cp "Upstream/yyjson-$yyjson_commit/src/yyjson.h" Sources/CYYJSON/include/yyjson.h
ln -sfn "yyjson-$yyjson_commit" Upstream/yyjson

for name in apache_builds canada citm_catalog github_events gsoc-2018 instruments marine_ik mesh numbers random twitter update-center; do
    if [ ! -f "Data/$name.json" ]; then
        curl -fsSL "$data_url/$name.json" -o "Data/$name.json"
    fi
done
