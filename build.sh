#!/bin/bash
set -e
swiftc -O -o sys_overlay sys_overlay.swift -framework AppKit -framework Foundation
echo "Built: ./sys_overlay"
