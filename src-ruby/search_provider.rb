# frozen_string_literal: true

# Copyright (c) 2013 Giovanni Campagna <scampa.giovanni@gmail.com>
# Copyright (C) 2015  Daiki Ueno <dueno@src.gnome.org>
#
# Gnome Weather is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by the
# Free Software Foundation; either version 2 of the License, or (at your
# option) any later version.
#
# Gnome Weather is distributed in the hope that it will be useful, but
# WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY
# or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU General Public License
# for more details.
#
# You should have received a copy of the GNU General Public License along
# with Gnome Weather; if not, write to the Free Software Foundation,
# Inc., 51 Franklin St, Fifth Floor, Boston, MA  02110-1301  USA

require_relative 'util'

module Characters
  MAX_SEARCH_RESULTS = 20

  class SearchProvider
    def initialize(application)
      @app = application
      @cancellable = Gio::Cancellable.new

      interface_xml = Gio::Resources.lookup_data(
        '/org/gnome/shell/ShellSearchProvider2.xml',
        Gio::ResourceLookupFlags::NONE
      ).to_s

      @impl = Gio::DBusExportedObject.wrap_js_object(interface_xml, self)
    end

    def export(connection, path)
      @impl.export(connection, path)
    end

    def unexport(connection)
      @impl.unexport_from_connection(connection)
    end

    def run_query(keywords, invocation)
      @app.hold
      @cancellable.cancel
      @cancellable.reset

      upper = keywords.map(&:upcase)
      criteria = Gc::SearchCriteria.new_keywords(upper)
      context = Gc::SearchContext.new(criteria: criteria, flags: Gc::SearchFlag::WORD)

      context.search(MAX_SEARCH_RESULTS, @cancellable) do |ctx, result|
        characters = []
        begin
          search_result = ctx.search_finish(result)
          characters = Util.search_result_to_array(search_result)
        rescue StandardError => e
          warn "Failed to search by keywords: #{e.message}"
        end
        invocation.return_value(GLib::Variant.new('(as)', [characters]))
        @app.release
      end
    end

    def GetInitialResultSetAsync(params, invocation)
      run_query(params[0], invocation)
    end

    def GetSubsearchResultSetAsync(params, invocation)
      run_query(params[1], invocation)
    end

    def GetResultMetas(identifiers)
      @app.hold
      ret = []

      identifiers.each do |character|
        name = Gc.character_name(character)
        name = if name.nil?
                 _('Unknown character name')
               else
                 Util.capitalize(name)
               end

        summary = ''
        unless Gc.character_is_composite(character)
          code_point = Util.to_code_point(character)
          code_point_hex = code_point.to_s(16).upcase
          summary = format('U+%s', code_point_hex)
        end

        icon_data = Util.character_to_icon_data(character)
        next unless icon_data

        ret << {
          'name' => GLib::Variant.new('s', name),
          'id' => GLib::Variant.new('s', character),
          'description' => GLib::Variant.new('s', summary),
          'clipboardText' => GLib::Variant.new('s', character),
          'icon-data' => icon_data
        }
      end

      @app.release
      ret
    end

    def ActivateResult(_id, _terms, _timestamp)
      puts 'activating result'
      notification = Gio::Notification.new(_('Character copied'))
      notification.body = _('Character was copied successfully')
      @app.send_notification(nil, notification)
    end

    def LaunchSearch(terms, timestamp)
      @app.activate
      window = @app.active_window
      window.set_search_keywords(terms)
      window.present_with_time(timestamp)
    end
  end
end
