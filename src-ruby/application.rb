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

require_relative 'util'
require_relative 'window'
require_relative 'search_provider'

module Characters
  APP_ID = 'org.gnome.Characters'
  VERSION = '49.0'

  class << self
    attr_accessor :settings
  end

  class Application < Adw::Application
    type_register 'CharactersApplication'

    def initialize
      super(
        application_id: APP_ID,
        flags: Gio::ApplicationFlags::FLAGS_NONE,
        resource_base_path: '/org/gnome/Characters'
      )

      GLib.set_application_name(_('Characters'))
      @search_provider = SearchProvider.new(self)
    end

    def do_startup
      super

      style_manager.color_scheme = Adw::ColorScheme::PREFER_LIGHT

      Util.init_actions(self, [
        { name: 'quit', activate: method(:on_quit) }
      ])

      set_accels_for_action('app.quit', ['<Primary>q'])
      set_accels_for_action('win.find', ['<Primary>f'])

      Characters.settings = Util.get_settings('org.gnome.Characters', '/org/gnome/Characters/')

      if (flags & Gio::ApplicationFlags::IS_SERVICE) != 0
        inactivity_timeout = 10_000
      end

      puts 'Characters Application started'
    end

    def do_dbus_register(connection, path)
      search_provider_path = "#{path}/SearchProvider"
      super(connection, search_provider_path)
      @search_provider.export(connection, search_provider_path)
      true
    end

    def do_activate
      window = active_window

      unless window
        window = MainWindow.new(self)
        window.add_css_class('devel') if APP_ID.end_with?('Devel')
      end

      window.present
      puts 'Characters Application activated'
    end

    def do_shutdown
      puts 'Characters Application exiting'
      super
    end

    private

    def on_quit(*_args)
      quit
    end
  end
end
