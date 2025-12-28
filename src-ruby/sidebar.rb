# frozen_string_literal: true

# Copyright (C) 2014-2017  Daiki Ueno <dueno@src.gnome.org>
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

require_relative 'sidebar_item'

module Characters
  class Sidebar < Adw::Bin
    type_register 'CharactersSidebar'

    class << self
      def init
        set_template(resource: '/org/gnome/Characters/sidebar.ui')
        bind_template_child('sidebar')
        bind_template_child('recentRow')
        bind_template_child('emojiSmileysRow')
        bind_template_child('emojiPeopleRow')
        bind_template_child('emojiAnimalsRow')
        bind_template_child('emojiFoodRow')
        bind_template_child('emojiActivitiesRow')
        bind_template_child('emojiTravelRow')
        bind_template_child('emojiObjectsRow')
        bind_template_child('emojiSymbolsRow')
        bind_template_child('emojiFlagsRow')
        bind_template_child('lettersPunctuationRow')
        bind_template_child('lettersArrowsRow')
        bind_template_child('lettersBulletsRow')
        bind_template_child('lettersPicturesRow')
        bind_template_child('lettersCurrencyRow')
        bind_template_child('lettersMathRow')
        bind_template_child('lettersLatinRow')
      end
    end

    attr_accessor :last_selected_item

    def initialize
      # Ensure SidebarItem type is registered
      Characters::SidebarItem
      super()
      @last_selected_item = nil

      sidebar.signal_connect('activated') do |_index|
        signal_emit('activated')
      end
    end

    def restore_selection
      sidebar.selected = @last_selected_item.get_index if @last_selected_item
    end

    def item_by_name(name)
      case name
      when 'smileys' then emojiSmileysRow
      when 'people' then emojiPeopleRow
      when 'animals' then emojiAnimalsRow
      when 'food' then emojiFoodRow
      when 'activities' then emojiActivitiesRow
      when 'travel' then emojiTravelRow
      when 'objects' then emojiObjectsRow
      when 'symbols' then emojiSymbolsRow
      when 'flags' then emojiFlagsRow
      when 'punctuation' then lettersPunctuationRow
      when 'arrows' then lettersArrowsRow
      when 'bullets' then lettersBulletsRow
      when 'pictures' then lettersPicturesRow
      when 'currency' then lettersCurrencyRow
      when 'math' then lettersMathRow
      when 'latin' then lettersLatinRow
      else recentRow
      end
    end

    def select_row_by_name(name)
      item = item_by_name(name)
      sidebar.selected = item.get_index
      signal_emit('activated')
    end

    def unselect_all
      sidebar.selected = Gtk::INVALID_LIST_POSITION
    end

    def mode
      sidebar.mode
    end

    def mode=(value)
      sidebar.mode = value
    end
  end
end
