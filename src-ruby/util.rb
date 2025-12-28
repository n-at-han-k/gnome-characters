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

module Characters
  module Util
    ACRONYMS = %w[CJK].freeze
    PREFIXES = %w[IDEOGRAPH- SELECTOR-].freeze

    module_function

    def init_actions(action_map, entries, context = nil)
      context ||= action_map
      entries.each do |entry|
        action = Gio::SimpleAction.new(
          entry[:name],
          entry[:parameter_type]
        )
        action.set_state(entry[:state]) if entry[:state]
        action.signal_connect('activate') { |*args| entry[:activate].call(*args) } if entry[:activate]
        action_map.add_action(action)
      end
    end

    def get_settings(schema_id, path = nil)
      schema_source = Gio::SettingsSchemaSource.default
      schema = schema_source.lookup(schema_id, true)

      unless schema
        warn "Missing GSettings schema #{schema_id}"
        exit(1)
      end

      if path
        Gio::Settings.new_full(schema, nil, path)
      else
        Gio::Settings.new_with_schema(schema)
      end
    end

    def flatpak?
      File.exist?('/.flatpak-info')
    end

    def get_input_sources
      if flatpak?
        begin
          # Use portal for flatpak
          connection = Gio::DBus.session
          reply = connection.call_sync(
            'org.freedesktop.portal.Desktop',
            '/org/freedesktop/portal/desktop',
            'org.freedesktop.portal.Settings',
            'ReadOne',
            GLib::Variant.new('(ss)', ['org.gnome.desktop.input-sources', 'sources']),
            nil,
            Gio::DBusCallFlags::NONE,
            -1,
            nil
          )
          variant = reply.get_child_value(0).get_variant
          return variant.value
        rescue StandardError => e
          warn "Failed to read settings from the settings portal: #{e.message}"
          return []
        end
      end

      settings = get_settings('org.gnome.desktop.input-sources', '/org/gnome/desktop/input-sources/')
      settings&.get_value('sources')&.value || []
    rescue StandardError
      []
    end

    def capitalize_word(word)
      return word if word.empty?

      word[0].upcase + word[1..].downcase
    end

    def capitalize(string)
      string.split(/\s+/).map do |word|
        next word if ACRONYMS.include?(word)

        prefix = PREFIXES.find { |p| word.start_with?(p) }
        if prefix
          capitalize_word(prefix) + word[prefix.length..]
        else
          capitalize_word(word)
        end
      end.join(' ')
    end

    def to_code_point(string)
      code_point = string.ord
      if code_point >= 0xD800 && code_point <= 0xDBFF
        high = code_point
        low = string[1].ord
        code_point = 0x10000 + (high - 0xD800) * 0x400 + (low - 0xDC00)
      end
      code_point
    end

    def search_result_to_array(result)
      characters = []
      result.len.times do |index|
        char = Gc.search_result_get(result, index)
        characters << char if char && !char.strip.empty?
      end
      characters
    end

    def character_to_icon_data(character)
      size = 48.0
      return nil if character.nil? || character.strip.empty?

      font_map = PangoCairo::FontMap.default
      context = font_map.create_context
      layout = Pango::Layout.new(context)
      layout.text = character
      white = Gdk::RGBA.new(1.0, 1.0, 1.0, 1.0)

      text_width, text_height = layout.pixel_size
      text_size = [text_width, text_height].max

      snapshot = Gtk::Snapshot.new

      origin_x = (text_size - text_width) / 2.0
      origin_y = (text_size - text_height) / 2.0
      origin = Graphene::Point.new(origin_x, origin_y)

      ratio = size / text_size
      snapshot.scale(ratio, ratio)

      snapshot.save
      snapshot.translate(origin)
      snapshot.append_layout(layout, white)
      snapshot.restore

      node = snapshot.to_node
      return nil unless node

      begin
        renderer = Gsk::GLRenderer.new
        renderer.realize(nil)
      rescue StandardError
        renderer = Gsk::CairoRenderer.new
        renderer.realize(nil)
      end

      rect = Graphene::Rect.new(
        Graphene::Point.new(0.0, 0.0),
        Graphene::Size.new(size, size)
      )
      texture = renderer.render_texture(node, rect)
      renderer.unrealize

      texture_downloader = Gdk::TextureDownloader.new(texture)
      texture_downloader.format = Gdk::MemoryFormat::R8G8B8A8
      bytes, stride = texture_downloader.download_bytes

      GLib::Variant.new_tuple([
        GLib::Variant.new('i', texture.width),
        GLib::Variant.new('i', texture.height),
        GLib::Variant.new('i', stride),
        GLib::Variant.new('b', true), # has alpha
        GLib::Variant.new('i', 8),    # bits per sample
        GLib::Variant.new('i', 4),    # channels
        GLib::Variant.new_from_bytes(GLib::VariantType.new('ay'), bytes, true)
      ])
    end
  end
end
