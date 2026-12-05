#!/bin/sh
D=docker
$D exec tjson-linux sh -c "mkdir -p /work && cd /src && cp -R Package.swift Sources Tests /work/ && cd /work && $*"
