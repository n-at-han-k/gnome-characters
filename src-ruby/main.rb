#!/usr/bin/env ruby
# frozen_string_literal: true

# Copyright (c) 2013 Giovanni Campagna <scampa.giovanni@gmail.com>
#
# Redistribution and use in source and binary forms, with or without
# modification, are permitted provided that the following conditions are met:
#   * Redistributions of source code must retain the above copyright
#     notice, this list of conditions and the following disclaimer.
#   * Redistributions in binary form must reproduce the above copyright
#     notice, this list of conditions and the following disclaimer in the
#     documentation and/or other materials provided with the distribution.
#   * Neither the name of the GNOME Foundation nor the
#     names of its contributors may be used to endorse or promote products
#     derived from this software without specific prior written permission.
#
# THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
# ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
# WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
# DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER BE LIABLE FOR ANY
# DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
# (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
# LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
# ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
# (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
# SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

# Ruby-GNOME bindings
require 'gtk4'
require 'adwaita'

# Load GObject Introspection libraries
require 'gobject-introspection'

# Load required typelibs
loader = GObjectIntrospection::Loader.new(self)

# Load Gc (GNOME Characters library)
Gc = GObjectIntrospection.load('Gc', '1.0')
GnomeDesktop = GObjectIntrospection.load('GnomeDesktop', '4.0')
Graphene = GObjectIntrospection.load('Graphene', '1.0')
Gsk = GObjectIntrospection.load('Gsk', '4.0')
PangoCairo = GObjectIntrospection.load('PangoCairo', '1.0')

# Gettext helper - simple implementation
def _(string)
  string
end

require_relative 'application'

def main(argv)
  # Ensure types are registered
  Characters::CharactersView
  Characters::Sidebar

  app = Characters::Application.new
  app.run(argv)
end

exit main(ARGV)
