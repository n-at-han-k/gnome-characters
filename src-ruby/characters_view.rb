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
  BASELINE_OFFSET = 0.85
  CELLS_PER_ROW = 5
  NUM_ROWS = 5
  NUM_COLUMNS = 3
  CELL_SIZE = 50

  def self.get_cell_size(font_description)
    return CELL_SIZE if font_description.nil? || font_description.size.zero?

    size = font_description.size
    size *= 72.0 / 96 if font_description.size_is_absolute?
    size * 2 / Pango::SCALE
  end

  class CharacterListRow
    def initialize(characters, font_description, overlay_font_description)
      @base_glyph_rect = nil
      @base_glyph_layout_baseline = nil
      @characters = characters
      @font_description = font_description
      @overlay_font_description = overlay_font_description
    end

    def snapshot(snapshot, x, y, pango_context, style_context)
      layout = Pango::Layout.new(pango_context)
      layout.font_description = @font_description

      cell_size = Characters.get_cell_size(@font_description)

      @characters.each_with_index do |character, i|
        cell_rect = Gdk::Rectangle.new(
          x + cell_size * i,
          y,
          cell_size,
          cell_size
        )

        layout.text = character
        snapshot.save

        if Gc.character_is_invisible(character)
          draw_bounding_box(snapshot, layout, style_context, cell_rect)
          draw_character_name(snapshot, pango_context, style_context, cell_rect, character)
        elsif layout.unknown_glyphs_count.zero?
          layout_baseline = layout.baseline
          logical_rect = layout.extents[0]
          snapshot.translate(Graphene::Point.new(
            x + cell_size * i - logical_rect.x.to_f / Pango::SCALE + (cell_size - logical_rect.width.to_f / Pango::SCALE) / 2,
            y + BASELINE_OFFSET * cell_size - layout_baseline.to_f / Pango::SCALE
          ))

          text_color = style_context.color
          snapshot.append_layout(layout, text_color)
        else
          draw_bounding_box(snapshot, layout, style_context, cell_rect)
          draw_character_name(snapshot, pango_context, style_context, cell_rect, character)
        end

        snapshot.restore
      end
    end

    private

    def compute_bounding_box(layout, cell_rect)
      if layout.unknown_glyphs_count.zero?
        ink_rect = layout.extents[1]
        layout_baseline = layout.baseline
        shape_rect = ink_rect
      else
        if @base_glyph_rect.nil?
          layout.text = 'AA'
          base_ink_rect = layout.extents[1]
          @base_glyph_layout_baseline = layout.baseline
          @base_glyph_rect = base_ink_rect
        end
        layout_baseline = @base_glyph_layout_baseline
        shape_rect = Pango::Rectangle.new(
          @base_glyph_rect.x,
          @base_glyph_rect.y,
          @base_glyph_rect.width,
          @base_glyph_rect.height
        )
      end

      {
        x: cell_rect.x - shape_rect.x.to_f / Pango::SCALE + (cell_rect.width - shape_rect.width.to_f / Pango::SCALE) / 2,
        y: cell_rect.y + BASELINE_OFFSET * cell_rect.height - layout_baseline.to_f / Pango::SCALE,
        width: shape_rect.width.to_f / Pango::SCALE,
        height: shape_rect.height.to_f / Pango::SCALE
      }
    end

    def draw_bounding_box(snapshot, pango_layout, style_context, cell_rect)
      snapshot.save

      shape_rect = compute_bounding_box(pango_layout, cell_rect)
      border_width = 1

      box_bg_color = style_context.color.dup
      box_bg_color.alpha = 0.05

      snapshot.append_color(
        box_bg_color,
        Graphene::Rect.new(
          Graphene::Point.new(shape_rect[:x] - border_width * 2, shape_rect[:y] - border_width * 2),
          Graphene::Size.new(shape_rect[:width] + border_width * 2, shape_rect[:height] + border_width * 2)
        )
      )

      snapshot.restore
    end

    def draw_character_name(snapshot, pango_context, style_context, cell_rect, uc)
      snapshot.save

      layout = Pango::Layout.new(pango_context)
      layout.width = (cell_rect.width * Pango::SCALE * 0.8).to_i
      layout.height = (cell_rect.height * Pango::SCALE * 0.8).to_i
      layout.wrap = Pango::WrapMode::WORD
      layout.ellipsize = Pango::EllipsizeMode::END
      layout.alignment = Pango::Alignment::CENTER
      layout.font_description = @overlay_font_description

      name = Gc.character_name(uc)
      text = name.nil? ? _('Unassigned') : Util.capitalize(name)
      layout.text = text

      logical_rect = layout.extents[0]
      snapshot.translate(Graphene::Point.new(
        cell_rect.x - logical_rect.x.to_f / Pango::SCALE + (cell_rect.width - logical_rect.width.to_f / Pango::SCALE) / 2,
        cell_rect.y - logical_rect.y.to_f / Pango::SCALE + (cell_rect.height - logical_rect.height.to_f / Pango::SCALE) / 2
      ))

      text_color = style_context.color
      snapshot.append_layout(layout, text_color)

      snapshot.restore
    end
  end

  class CharactersView < Gtk::Widget
    type_register 'CharactersCharactersView'

    attr_reader :font_description
    attr_accessor :baseline, :loading

    def initialize
      super(
        overflow: Gtk::Overflow::HIDDEN
      )

      @vadjustment = Gtk::Adjustment.new(0, 0, 0, 0, 0, 0)
      @hadjustment = Gtk::Adjustment.new(0, 0, 0, 0, 0, 0)

      @scripts = []
      @scripts_loaded = false

      context = pango_context
      @font_description = context.font_description.dup
      @font_description.set_absolute_size(CELL_SIZE * Pango::SCALE * 96 / 72)

      @selected_character = nil
      @characters = []
      @search_context = nil
      @cancellable = Gio::Cancellable.new
      @cancellable.signal_connect('cancelled') do
        @search_context = nil
        @characters = []
      end

      @cells_per_row = CELLS_PER_ROW
      @num_rows = NUM_ROWS
      @rows = []
      @offset_x = 0
      @loading = false
      @baseline = true

      gesture_click = Gtk::GestureClick.new
      gesture_click.signal_connect('pressed') { |_gesture, _n_press, x, y| on_button_press(x, y) }
      gesture_click.signal_connect('released') { on_button_release }
      add_controller(gesture_click)

      @vadjustment.signal_connect('value-changed') { queue_draw }
      @hadjustment.signal_connect('value-changed') { queue_draw }
    end

    def vadjustment
      @vadjustment
    end

    def vadjustment=(adj)
      @vadjustment = adj
      @vadjustment.signal_connect('value-changed') { queue_draw }
    end

    def hadjustment
      @hadjustment
    end

    def hadjustment=(adj)
      @hadjustment = adj
      @hadjustment.signal_connect('value-changed') { queue_draw }
    end

    def hscroll_policy
      Gtk::ScrollablePolicy::NATURAL
    end

    def vscroll_policy
      Gtk::ScrollablePolicy::NATURAL
    end

    def loading
      @loading
    end

    def loading=(value)
      @loading = value
      notify('loading')
    end

    def on_button_press(x, y)
      hadj = hadjustment
      vadj = vadjustment

      cell_size = Characters.get_cell_size(@font_description)
      col = [[@cells_per_row - 1, ((x + hadj.value - @offset_x) / cell_size).floor].min, 0].max
      row = ((y + vadj.value) / cell_size).floor

      index = row * @cells_per_row + col
      @selected_character = index < @characters.length ? @characters[index] : nil
    end

    def on_button_release
      signal_emit('character-selected', @selected_character) if @selected_character
    end

    def do_measure(orientation, _for_size)
      if orientation == Gtk::Orientation::HORIZONTAL
        cell_size = Characters.get_cell_size(@font_description)
        min_width = NUM_COLUMNS * cell_size
        nat_width = [@cells_per_row, NUM_COLUMNS].max * cell_size
        [min_width, nat_width, -1, -1]
      else
        height = [@rows.length, @num_rows].max * Characters.get_cell_size(@font_description)
        [height, height, -1, -1]
      end
    end

    def do_snapshot(snapshot)
      vadj = vadjustment
      style_context = self.style_context
      pango_ctx = pango_context

      cell_size = Characters.get_cell_size(@font_description)
      scroll_pos = vadj.value.floor

      start_row = [0, (scroll_pos / cell_size).floor].max
      end_row = [@rows.length, ((scroll_pos + vadj.page_size) / cell_size).ceil].min
      offset_y = scroll_pos % cell_size

      snapshot.translate(Graphene::Point.new(0, -offset_y))

      border_result = style_context.lookup_color('borders')
      border_color = border_result[1] if border_result[0]
      allocated_width = allocation.width
      @offset_x = (allocated_width - cell_size * @cells_per_row) / 2

      (start_row...end_row).each do |index|
        y = (index - start_row) * cell_size

        if @baseline && border_color
          snapshot.append_color(
            border_color,
            Graphene::Rect.new(
              Graphene::Point.new(0, y + BASELINE_OFFSET * cell_size),
              Graphene::Size.new(allocated_width, 1.0)
            )
          )
        end

        @rows[index]&.snapshot(snapshot, @offset_x, y, pango_ctx, style_context)
      end
    end

    def do_size_allocate(width, height, baseline)
      cell_size = Characters.get_cell_size(@font_description)
      cells_per_row = (width / cell_size).floor

      if cells_per_row != @cells_per_row
        @cells_per_row = cells_per_row
        reflow
      end

      max_height = ((@rows.length + BASELINE_OFFSET) * cell_size).floor
      max_width = cells_per_row * cell_size

      hadj = hadjustment
      vadj = vadjustment
      vadj.configure(vadj.value, 0.0, max_height, 0.1 * height, 0.9 * height, [height, max_height].min)
      hadj.configure(hadj.value, 0.0, max_width, 0.1 * width, 0.9 * width, [width, max_width].min)
    end

    def create_character_list_row(characters)
      context = pango_context
      overlay_font_description = context.font_description.dup
      overlay_font_description.size = (overlay_font_description.size * 0.8).to_i

      CharacterListRow.new(characters, @font_description, overlay_font_description)
    end

    def font_description=(font_description)
      @font_description = font_description
    end

    def reflow
      @rows = []
      start = 0
      stop = 1

      while stop <= @characters.length
        if (stop % @cells_per_row).zero?
          row_characters = @characters[start...stop]
          row = create_character_list_row(row_characters)
          @rows << row
          start = stop
        end
        stop += 1
      end

      if start != stop - 1
        row_characters = @characters[start...stop]
        row = create_character_list_row(row_characters)
        @rows << row
      end
    end

    def set_characters(characters)
      @characters = characters
      reflow
      queue_resize
    end

    def add_search_result(result)
      characters = Util.search_result_to_array(result)
      set_characters(@characters + characters)
    end

    def search_with_context(context, &block)
      context.search(-1, @cancellable) do |ctx, result|
        begin
          search_result = ctx.search_finish(result)
          add_search_result(search_result)
          block&.call(@characters.length)
        rescue StandardError => e
          warn "Failed to search: #{e.message}"
          block&.call(0)
        end
      end
    end

    def search_by_category(category)
      @characters = []
      self.baseline = category <= Gc::Category::LETTER_LATIN

      if category == Gc::Category::LETTER_LATIN
        unless @scripts_loaded
          populate_scripts do
            search_by_scripts
          end
          return
        end
        search_by_scripts
        return
      end

      criteria = Gc::SearchCriteria.new_category(category)
      @search_context = Gc::SearchContext.new(criteria: criteria)
      search_with_context(@search_context)
    end

    def search_by_keywords(keywords, &block)
      @characters = []
      criteria = Gc::SearchCriteria.new_keywords(keywords)
      @search_context = Gc::SearchContext.new(
        criteria: criteria,
        flags: Gc::SearchFlag::WORD
      )
      search_with_context(@search_context, &block)
    end

    def search_by_scripts
      criteria = Gc::SearchCriteria.new_scripts(@scripts)
      @search_context = Gc::SearchContext.new(criteria: criteria)
      search_with_context(@search_context)
    end

    def cancel_search
      @cancellable.cancel
      @cancellable.reset
    end

    def scripts
      @scripts
    end

    def populate_scripts(&block)
      self.loading = true
      sources = Util.get_input_sources

      has_ibus = sources.any? { |source| source[0] == 'ibus' }
      if has_ibus
        ensure_ibus_language_list(sources) { finish_build_script_list(sources, &block) }
      else
        finish_build_script_list(sources, &block)
      end
    end

    def ensure_ibus_language_list(sources, &block)
      return if defined?(@ibus_language_list)

      @ibus_language_list = {}

      begin
        require 'ibus'
        IBus.init
        bus = IBus::Bus.new
        if bus.is_connected?
          bus.list_engines_async(-1, nil) do |_bus, result|
            begin
              engines = bus.list_engines_async_finish(result)
              engines.each do |engine|
                language = engine.language
                @ibus_language_list[engine.name] = language if language
              end
            rescue StandardError => e
              warn "Failed to list engines: #{e.message}"
            end
            block&.call
          end
          return
        end
      rescue LoadError
        # IBus not available
      end

      block&.call
    end

    def finish_build_script_list(sources, &block)
      xkb_info = GnomeDesktop::XkbInfo.new
      languages = []

      sources.each do |type, id|
        case type
        when 'xkb'
          if xkb_info.respond_to?(:get_languages_for_layout)
            languages.concat(xkb_info.get_languages_for_layout(id))
          end
        when 'ibus'
          languages << @ibus_language_list[id] if @ibus_language_list&.key?(id)
        end
      end

      languages << Gc.get_current_language

      all_scripts = []
      languages.each do |language|
        normalized = GnomeDesktop.normalize_locale(language)
        next if normalized.nil?

        scripts = Gc.get_scripts_for_language(language)
        scripts.each do |script|
          next if [GLib::UnicodeScript::LATIN, GLib::UnicodeScript::HAN].include?(script)
          next if all_scripts.include?(script)

          all_scripts << script
        end
      end

      all_scripts.unshift(GLib::UnicodeScript::LATIN)

      @scripts = all_scripts
      @scripts_loaded = true
      self.loading = false

      block&.call
    end
  end
end
