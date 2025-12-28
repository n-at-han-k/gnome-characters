# frozen_string_literal: true

# Copyright (C) 2014-2015  Daiki Ueno <dueno@src.gnome.org>
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License
# as published by the Free Software Foundation; either version 2
# of the License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.

require_relative 'util'

module Characters
  class CharacterDialog < Adw::Dialog
    type_register 'CharactersCharacterDialog'

    class << self
      def init
        set_template(resource: '/org/gnome/Characters/character_dialog.ui')
        bind_template_child('characterStack')
        bind_template_child('navigationView')
        bind_template_child('characterLabel')
        bind_template_child('missingLabel')
        bind_template_child('detailRow')
        bind_template_child('detailLabel')
        bind_template_child('seeAlsoRow')
        bind_template_child('relatedPage')
        bind_template_child('relatedListbox')
        bind_template_child('toastOverlay')
      end
    end

    def initialize(character, font_description)
      super()
      @cancellable = Gio::Cancellable.new
      @font_description = font_description
      @related = nil
      @character = nil

      actions = Gio::SimpleActionGroup.new
      Util.init_actions(actions, [
        { name: 'copy', activate: method(:copy_character) }
      ])
      insert_action_group('character', actions)

      relatedPage.signal_connect('hidden') { populate_related_page }

      set_character(character)
    end

    def finish_search(result)
      @related = result
      seeAlsoRow.visible = result.len.positive?

      populate_related_page unless relatedPage.mapped?
    end

    def populate_related_page
      return unless @related

      relatedListbox.remove_all

      @related.len.times do |index|
        uc = Gc.search_result_get(@related, index)
        name = Gc.character_name(uc)
        next if name.nil?

        row = Adw::ActionRow.new
        row.title = Util.capitalize(name)

        label = Gtk::Label.new(uc)
        label.valign = Gtk::Align::CENTER
        label.halign = Gtk::Align::CENTER
        label.width_request = 45
        row.add_prefix(label)

        row.signal_connect('activated') do
          set_character(uc)
          navigationView.pop
        end
        row.activatable = true
        relatedListbox.append(row)
      end
    end

    def set_character(uc)
      @character = uc

      name = Gc.character_name(@character)
      name = Util.capitalize(name) if name

      if Gc.character_is_composite(uc)
        detailRow.hide

        name = _('Unknown character name') if name.nil?
      else
        code_point = Util.to_code_point(@character)
        code_point_hex = code_point.to_s(16).upcase

        detailLabel.label = format('U+%04s', code_point_hex)
        detailRow.show

        name = format('U+%04s', code_point_hex) if name.nil?
      end

      self.title = name || ''
      characterLabel.label = @character

      pango_context = characterLabel.pango_context
      pango_context.font_description = @font_description

      pango_layout = Pango::Layout.new(pango_context)
      pango_layout.text = @character

      if pango_layout.unknown_glyphs_count.zero?
        characterStack.visible_child_name = 'character'
      else
        font_family = @font_description.family
        missingLabel.label = _('%s is not included in %s') % [name, font_family]
        characterStack.visible_child_name = 'missing'
      end

      @cancellable.cancel
      @cancellable.reset

      criteria = Gc::SearchCriteria.new_related(@character)
      context = Gc::SearchContext.new(criteria: criteria)

      context.search(-1, @cancellable) do |ctx, result|
        begin
          search_result = ctx.search_finish(result)
          finish_search(search_result)
        rescue StandardError => e
          warn "Failed to search related: #{e.message}"
        end
      end

      seeAlsoRow.visible = false
    end

    def copy_character(*_args)
      display = Gdk::Display.default
      clipboard = display.clipboard

      clipboard.set(@character)
      signal_emit('character-copied', @character)

      toast = Adw::Toast.new(title: _('Character copied to clipboard'))
      toast.timeout = 2
      toastOverlay.add_toast(toast)
    end
  end
end
