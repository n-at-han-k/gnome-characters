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
require_relative 'sidebar'
require_relative 'characters_view'
require_relative 'character_dialog'

module Characters
  class MainWindow < Adw::ApplicationWindow
    type_register 'CharactersMainWindow'

    class << self
      def init
        set_template(resource: '/org/gnome/Characters/window.ui')
        bind_template_child('searchButton')
        bind_template_child('search-bar')
        bind_template_child('searchEntry')
        bind_template_child('container')
        bind_template_child('sidebar')
        bind_template_child('splitView')
        bind_template_child('mainStack')
        bind_template_child('contentChild')
        bind_template_child('charactersView')
        bind_template_child('scrolledWindow')
        bind_template_child('primaryMenuButton')
      end
    end

    attr_reader :recent_characters
    attr_accessor :max_recent_characters

    def initialize(application)
      super(application: application, title: GLib.application_name)

      @search_keywords = []
      @character_lists = {}
      @recent_character_lists = {}
      @max_recent_characters = 100

      charactersView.signal_connect('character-selected') do |_widget, uc|
        handle_character_selected(uc)
      end

      self.sidebar.signal_connect('activated') do
        adj = scrolledWindow.vadjustment
        adj.value = 0.0
        charactersView.queue_resize

        item = self.sidebar.sidebar.selected_item
        if item
          self.sidebar.last_selected_item = item
          set_page(item)
          contentChild.title = item.title
          splitView.show_content = true
        end
      end

      # Load recent characters from settings
      @recent_characters = Characters.settings.get_value('recent-characters').to_a rescue []
      Characters.settings.bind('max-recent-characters', self, 'max-recent-characters', Gio::SettingsBindFlags::DEFAULT)

      Util.init_actions(self, [
        { name: 'about', activate: method(:show_about) },
        {
          name: 'find',
          activate: ->(*_args) { searchButton.active = !searchButton.active }
        }
      ])

      searchButton.bind_property(
        'active',
        send('search-bar'),
        'search-mode-enabled',
        GLib::BindingFlags::SYNC_CREATE | GLib::BindingFlags::BIDIRECTIONAL
      )

      searchButton.signal_connect('toggled') do |btn|
        if btn.active?
          searchEntry.grab_focus
        else
          searchEntry.text = ''
        end
        self.search_active = btn.active?
      end

      searchEntry.signal_connect('search-changed') { |entry| handle_search_changed(entry) }
      searchEntry.set_key_capture_widget(self)
      searchEntry.signal_connect('search-started') do
        self.search_active = true
        searchButton.active = true
      end
      searchEntry.signal_connect('stop-search') do
        self.search_active = false
        searchButton.active = false
      end

      charactersView.signal_connect('notify::loading') do |view|
        if view.loading
          mainStack.visible_child_name = 'loading'
        else
          mainStack.visible_child_name = 'character-list'
          mainStack.queue_draw
        end
      end
    end

    def do_map
      super
      if @recent_characters.any?
        sidebar.select_row_by_name('recent')
      else
        sidebar.select_row_by_name('smileys')
      end
    end

    def search_active=(value)
      if value
        sidebar.unselect_all
        contentChild.title = _('Search Result')
      else
        sidebar.restore_selection
      end
    end

    def handle_search_changed(entry)
      text = entry.text.strip
      keywords = text.empty? ? [] : text.split(/\s+/).map(&:upcase)

      if keywords != @search_keywords
        charactersView.cancel_search
        @search_keywords = keywords
        search_by_keywords(@search_keywords) if @search_keywords.any?
      end
      true
    end

    def show_about(*_args)
      about_dialog = Adw::AboutDialog.new(
        application_name: _('Characters'),
        application_icon: Characters::APP_ID,
        developer_name: _('The GNOME Project'),
        designers: [
          'Allan Day <allanpday@gmail.com>',
          'Jakub Steiner <jimmac@gmail.com>',
          'Hylke Bons <hello@planetpeanut.studio>'
        ],
        developers: [
          'Daiki Ueno <dueno@src.gnome.org>',
          'Giovanni Campagna <scampa.giovanni@gmail.com>'
        ],
        translator_credits: _('translator-credits'),
        copyright: 'Copyright 2014-2018 Daiki Ueno',
        license_type: Gtk::License::GPL_2_0,
        version: Characters::VERSION,
        website: 'https://apps.gnome.org/Characters/',
        issue_url: 'https://gitlab.gnome.org/GNOME/gnome-characters/-/issues/'
      )

      about_dialog.present(self)
    end

    def max_recent_characters
      @max_recent_characters
    end

    def max_recent_characters=(value)
      @max_recent_characters = value
      if @recent_characters.length > @max_recent_characters
        @recent_characters = @recent_characters[0, @max_recent_characters]
      end
    end

    def search_by_keywords(keywords)
      charactersView.search_by_keywords(keywords) do |total_results|
        if total_results.zero?
          mainStack.visible_child_name = 'no-results'
        else
          mainStack.visible_child_name = 'character-list'
        end
      end
    end

    def set_search_keywords(terms)
      searchEntry.text = terms.join(' ')
      searchButton.active = true
    end

    def set_page(page_item)
      if page_item.category == Gc::Category::NONE
        # Always draw a baseline for recent view
        charactersView.baseline = true
        if @recent_characters.empty?
          mainStack.visible_child_name = 'empty-recent'
        else
          charactersView.set_characters(@recent_characters)
          mainStack.visible_child_name = 'character-list'
        end
      else
        charactersView.search_by_category(page_item.category)
        mainStack.visible_child_name = 'character-list'
      end
    end

    def add_to_recent(uc)
      unless @recent_characters.include?(uc)
        @recent_characters.unshift(uc)
        if @recent_characters.length > @max_recent_characters
          @recent_characters = @recent_characters[0, @max_recent_characters]
        end
        Characters.settings.set_value(
          'recent-characters',
          GLib::Variant.new_strv(@recent_characters)
        )
      end
    end

    def handle_character_selected(uc)
      dialog = CharacterDialog.new(uc, charactersView.font_description)
      dialog.signal_connect('character-copied') do |_widget, char|
        add_to_recent(char)
      end
      dialog.present(self)
    end
  end
end
