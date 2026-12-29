#!/bin/sh
set -eu

cd /app

PHX_SERVER="${PHX_SERVER:-true}"
export PHX_SERVER

/app/bin/ankommen eval "Ankommen.Release.prepare"
exec /app/bin/ankommen start
