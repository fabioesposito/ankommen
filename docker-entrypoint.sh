#!/bin/sh
set -eu

cd /app

PHX_SERVER="${PHX_SERVER:-true}"
export PHX_SERVER

/app/bin/german_b1 eval "GermanB1.Release.prepare"
exec /app/bin/german_b1 start
