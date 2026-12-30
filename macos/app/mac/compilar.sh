#!/bin/bash
# Compila as janelas do macOS: binário universal (Apple Silicon e Intel), macOS 11 ou mais novo.
# Precisa das ferramentas de linha de comando da Apple (swiftc). O binário vai junto no pacote.
set -e
cd "$(dirname "$0")"
tmp="$(mktemp -d)"
for arq in arm64 x86_64; do
    swiftc -O -swift-version 5 -target "$arq-apple-macos11" -o "$tmp/$arq" Modelo.swift Icones.swift Escolha.swift Gerenciar.swift main.swift
done
lipo -create "$tmp/arm64" "$tmp/x86_64" -output 'TechHub'
rm -rf "$tmp"
# assinatura local (ad hoc): o Apple Silicon não roda binário sem assinatura
codesign --force --sign - 'TechHub'
lipo -info 'TechHub'
