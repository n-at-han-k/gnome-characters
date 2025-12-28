#!/bin/bash
# Run the Ruby version of GNOME Characters

# Set up the resource path
export GIO_EXTRA_MODULES="${GIO_EXTRA_MODULES:-}"

# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Add Ruby source to load path
export RUBYLIB="${SCRIPT_DIR}/src-ruby:${RUBYLIB:-}"

# Compile resources if needed (optional - uses existing gresource)
# glib-compile-resources --sourcedir="${SCRIPT_DIR}/data" \
#   --target="${SCRIPT_DIR}/data/org.gnome.Characters.gresource" \
#   "${SCRIPT_DIR}/data/org.gnome.Characters.data.gresource.xml"

# Run the Ruby application
exec ruby "${SCRIPT_DIR}/src-ruby/main.rb" "$@"
