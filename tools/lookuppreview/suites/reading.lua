--[[
Reading comfort: card height and text size, the source language, the sentence,
which cards are shown and in which order, and keys.

  height          spreading two fingers on the carousel expands the cards and
                  pinching compacts them, keeping the same proportion of the
                  content in view; the header's button does the same, its icon
                  showing what it will do; the setting makes new lookups open
                  expanded
  text size       a larger text size lays the content on more pages
  side previews   switching to tabs with the carousel open places it for its
                  new height, inside the screen
  source          the card's language menu offers the source language of this
                  lookup first; choosing one translates from it, without
                  changing KOReader's setting
  sentence        the Translate card can translate the whole sentence around
                  the selection, showing it, and go back to the selection; a
                  lookup made inside the carousel has no sentence
  cards           a hidden card is left out of the carousel, its action left to
                  KOReader; the order is the one chosen; "last card used" opens
                  a lookup from the book on the card it was closed on
  keys            left and right go to the previous and next card, page turn
                  buttons scroll the card
  results         the dictionary results drop from the card's subtitle: inside
                  the card when they fit, across its edge on a compact card,
                  a page at a time when not even the screen has room; opening
                  on the page of the result shown; the languages of Translate
                  (with its source languages in a submenu) and Wikipedia too;
                  keys (Up, Down, Press, page turns, Left, Right, Back) and a
                  disabled item
]]

local PAGE_DICTIONARY, PAGE_TRANSLATION, PAGE_WIKIPEDIA = 1, 2, 3

return function(H, ui)
	local plugin = H.plugin
	local Screen = require("device").screen
	H.stubOnline(function(text, target)
		return "[" .. tostring(target) .. "] " .. text
	end, function(text)
		return { { title = text, extract = "An article about " .. text .. "." } }
	end)

	local function longResults()
		local lines = {}
		for index = 1, 120 do
			lines[#lines + 1] = string.format("Line %d of a definition long enough to take several pages.", index)
		end
		return { { dict = "Long", word = "palavra", definition = table.concat(lines, "\n") } }
	end

	local function center()
		local area = H.popup().visible_dimen
		return area.x + math.floor(area.w / 2), area.y + math.floor(area.h / 2)
	end

	local RESULTS_HINT = "Choose which dictionary result to show"
	local PAGE_MENU_ITEM_HEIGHT = Screen:scaleBySize(34)

	local function manyResults(count, name)
		local results = {}
		for index = 1, count do
			results[index] = { dict = (name or "Dictionary ") .. index, word = "palavra", definition = "Definition " .. index .. "." }
		end
		return results
	end

	-- The active card's area on screen, without its shadow.
	local function cardBounds()
		local popup = H.popup()
		local dimen = popup:getActiveCardDirtyDimen()
		return { x = dimen.x, y = dimen.y, w = popup.card_width, h = popup.card_container.card_height }
	end

	-- Taps item `index` of the list, going to its page first.
	local function tapMenuItem(menu, index)
		local pinned = #menu.pinned_items
		local row = index
		if index > pinned then
			local paged = index - pinned
			local page = math.floor((paged - 1) / menu.rows_per_page) + 1
			menu:goToPage(page)
			row = pinned + paged - (page - 1) * menu.rows_per_page
		end
		local area = menu.visible_dimen
		H.gesture("tap", area.x + math.floor(area.w / 2), area.y + menu.border_size + math.floor((row - 0.5) * PAGE_MENU_ITEM_HEIGHT))
	end

	local function activeText(menu)
		for _, item in ipairs(menu.items) do
			if item.active then
				return item.text
			end
		end
		return ""
	end

	local function cardHeight()
		return H.popup() and H.popup().card_height
	end

	local compact = math.floor(Screen:getHeight() * 0.38)
	local expanded = math.floor(Screen:getHeight() * 0.75)
	local page_before, count_before

	-- ---- height --------------------------------------------------------------
	H.step(0.5, function()
		ui.dictionary:showDict("palavra", longResults())
	end)
	H.step(1, function()
		H.check("cards open compact", cardHeight() == compact, cardHeight())
		local html = H.activeHtml()
		for _ = 1, 4 do
			html:scrollText(1)
		end
		page_before, count_before = H.activePage()
		local x, y = center()
		H.gesture("spread", x, y, { distance = 200, direction = "horizontal" })
	end)
	H.step(1, function()
		H.check("a spread expands them", cardHeight() == expanded, cardHeight())
		local page, count = H.activePage()
		local expected = 1 + math.floor((page_before - 1) * count / count_before)
		H.check("keeping the same proportion of the content in view", page == expected, string.format("%d of %d (expected %d; was %d of %d)", page, count, expected, page_before, count_before))
		local area = H.popup().visible_dimen
		H.check("inside the screen", area.y >= 0 and area.y + area.h <= Screen:getHeight(), area.y .. "+" .. area.h)
		local x, y = center()
		H.gesture("pinch", x, y, { distance = 200, direction = "horizontal" })
	end)
	H.step(1, function()
		H.check("a pinch compacts them again", cardHeight() == compact, cardHeight())
		H.check("back at the same place", H.activePage() == page_before, H.activePage())
		local button = H.findButton("Expand the card")
		H.check("the header offers to expand the card", button ~= nil, table.concat(H.buttonHints(), " | "))
		H.check("by an icon, unfold_more.svg", button and tostring(button.icon_file):find("/icons/unfold_more.svg", 1, true) ~= nil, button and tostring(button.icon_file))
		H.check("and not to make it compact", H.findButton("Make the card compact") == nil)
		H.tapButton("Expand the card")
	end)
	H.step(1, function()
		H.check("tapping it expands the cards", cardHeight() == expanded, cardHeight())
		local page, count = H.activePage()
		local expected = 1 + math.floor((page_before - 1) * count / count_before)
		H.check("keeping the same proportion in view, as the spread", page == expected, string.format("%d of %d (expected %d)", page, count, expected))
		local button = H.findButton("Make the card compact")
		H.check("then it offers to make it compact", button ~= nil, table.concat(H.buttonHints(), " | "))
		H.check("by an icon, unfold_less.svg", button and tostring(button.icon_file):find("/icons/unfold_less.svg", 1, true) ~= nil, button and tostring(button.icon_file))
		H.tapButton("Make the card compact")
	end)
	H.step(1, function()
		H.check("tapping it again compacts them", cardHeight() == compact, cardHeight())
		H.check("back at the same place again", H.activePage() == page_before, H.activePage())
		H.closeCarousel()
	end)
	H.step(0.5, function()
		H.menuItem("Appearance", "Card height", "Expanded").callback()
		ui.dictionary:showDict("palavra", longResults())
	end)
	H.step(1, function()
		H.check("with the setting, new lookups open expanded", cardHeight() == expanded, cardHeight())
		H.menuItem("Appearance", "Card height", "Compact").callback()
		H.check("and changing it with the carousel open applies at once", cardHeight() == compact, cardHeight())
	end)

	-- ---- text size -----------------------------------------------------------
	H.step(0.5, function()
		count_before = select(2, H.activePage())
		H.menuItem("Appearance", "Text size", "24").callback()
	end)
	H.step(0.5, function()
		local count = select(2, H.activePage())
		H.check("a larger text takes more pages", count > count_before, count_before .. " -> " .. count)
		H.menuItem("Appearance", "Text size", "18").callback()
	end)

	-- ---- side previews -------------------------------------------------------
	H.step(0.5, function()
		H.menuItem("Appearance", "Display style", "Tabs").callback()
	end)
	H.step(0.5, function()
		local area = H.popup().visible_dimen
		H.check("switching to tabs keeps the carousel inside the screen", area.y + area.h <= Screen:getHeight(), area.y .. "+" .. area.h .. " of " .. Screen:getHeight())
		H.menuItem("Appearance", "Display style", "Carousel").callback()
	end)
	-- A new carousel is drawn on the next refresh; a tap before that would land
	-- on buttons not placed yet, which no finger can do.
	H.step(0.5, function()
		H.closeCarousel()
	end)

	-- ---- source --------------------------------------------------------------
	H.step(0.5, function()
		H.holdWord("casa")
	end)
	H.step(0.5, function()
		ui.highlight:translate()
	end)
	local main_menu
	H.step(1, function()
		local edit_icon = plugin:getPluginIconFile("edit") or ""
		H.check("the edit button uses the plugin's edit_lookup.svg", edit_icon:find("/icons/edit_lookup.svg", 1, true) ~= nil, edit_icon)
		H.tapButton("Choose the languages to translate from and into")
	end)
	H.step(0.5, function()
		main_menu = plugin.language_menu
		local first = main_menu and main_menu.items and main_menu.items[1]
		H.check("the language menu drops from the subtitle", main_menu and main_menu.anchor_dimen ~= nil and main_menu.visible_dimen ~= nil)
		H.check("the language menu offers the source language first", first and first.text:find("Translate from", 1, true) == 1 and first.sub_items ~= nil, first and first.text)
		H.check("set apart from the target languages", first and first.separator)
		H.check("and on every page, also the one the list opens on", main_menu and main_menu.pinned_items[1] == first and (main_menu.page_count == 1 or main_menu.page > 1), main_menu and string.format("page %d of %d", main_menu.page, main_menu.page_count))
		H.check("the target language is marked", main_menu and activeText(main_menu):find("(en", 1, true) ~= nil, main_menu and activeText(main_menu))
		tapMenuItem(main_menu, 1)
	end)
	H.step(0.5, function()
		local sub = plugin.language_menu
		H.check("tapping it opens the source languages in its place", sub and sub ~= main_menu and sub.items[1].back, sub and sub.items[1].text)
		H.check("from the same button", sub and sub.anchor_dimen == main_menu.anchor_dimen)
		H.check("the ‹ row on every page too", sub and sub.pinned_items[1] == sub.items[1])
		tapMenuItem(sub, 1)
	end)
	H.step(0.5, function()
		local menu = plugin.language_menu
		H.check("its ‹ row goes back to the target languages", menu and menu.items[1].sub_items ~= nil, menu and menu.items[1].text)
		tapMenuItem(menu, 1)
	end)
	H.step(0.5, function()
		local sub = plugin.language_menu
		local spanish
		for index, item in ipairs(sub and sub.items or {}) do
			if item.text:find("(es)", 1, true) then
				spanish = index
			end
		end
		H.check("Spanish is offered", spanish ~= nil)
		tapMenuItem(sub, spanish)
	end)
	H.step(0.5, function()
		H.check("choosing one closes the list", plugin.language_menu == nil)
	end)
	H.step(1, function()
		H.check("choosing one translates from it", H.calls.last_source == "es", H.calls.last_source)
		local payload = plugin:getPagePayload(plugin.current_state, PAGE_TRANSLATION, true)
		H.check("and the subtitle says so", payload.subtitle:find("Spanish", 1, true) ~= nil, payload.subtitle)
		H.check("without changing KOReader's setting", G_reader_settings:readSetting("translator_from_language") == nil)
	end)

	-- ---- sentence ------------------------------------------------------------
	H.step(0.3, function()
		local button = H.findButton("Translate the whole sentence")
		H.check("the sentence is offered", button ~= nil, table.concat(H.buttonHints(), " | "))
		H.check("by an icon, translate_sentence.svg", button and tostring(button.icon_file):find("/icons/translate_sentence.svg", 1, true) ~= nil, button and tostring(button.icon_file))
		H.tapButton("Translate the whole sentence")
	end)
	H.step(1, function()
		H.check("and translated", H.calls.last_translation == "O livro fica na casa qqqzzzz.", H.calls.last_translation)
		local payload = plugin:getPagePayload(plugin.current_state, PAGE_TRANSLATION, true)
		H.check("showing the sentence", payload.html_body:find("lp-source", 1, true) ~= nil and payload.html_body:find("O livro fica", 1, true) ~= nil)
		local count = H.calls.translation
		local button = H.findButton("Translate only the selected text")
		H.check("the button's icon turns into translate_selection.svg", button and tostring(button.icon_file):find("/icons/translate_selection.svg", 1, true) ~= nil, button and tostring(button.icon_file))
		H.check("the selection can be translated again", H.tapButton("Translate only the selected text"))
		H.step(1, function()
			H.check("with no new query", H.calls.translation == count and H.status(PAGE_TRANSLATION) == "done", H.calls.translation .. " " .. count)
			plugin:lookUpInPreview("mesa")
		end)
		H.step(1, function()
			local hints = table.concat(H.buttonHints(), " | ")
			H.check("a lookup made inside the carousel has no sentence", not hints:find("whole sentence", 1, true), hints)
			H.closeCarousel()
		end)

		-- The sentence of a selection, from the book itself: a selection that is
		-- already the sentence but for its final period offers none (it would
		-- translate the same thing), and one at the very start of the text gets
		-- its sentence with nothing repeated.
		H.step(0.5, function()
			local function sentenceOf(text)
				local hit = ui.document:findAllText(text, false, 0, 1)[1]
				plugin.selection_snapshot = { selected_text = { text = text, pos0 = hit.start, pos1 = hit["end"] } }
				return plugin:getSelectionSentence({})
			end
			local sentence = sentenceOf("livro fica na casa qqqzzzz")
			H.check("a selection shorter than its sentence offers it", sentence == "O livro fica na casa qqqzzzz.", sentence)
			sentence = sentenceOf("O livro")
			H.check("also at the start of the text, with nothing repeated", sentence == "O livro fica na casa qqqzzzz.", sentence)
			sentence = sentenceOf("O livro fica na casa qqqzzzz")
			H.check("a selection that is the sentence but for its final period offers no sentence", sentence == nil, sentence)
			sentence = sentenceOf("near a bookshop")
			-- KOReader gives no context after the last word of the text, so the
			-- sentence comes without its final period there.
			H.check("one at the end of the text gets its sentence", sentence == "The house is near a bookshop", sentence)
			plugin.selection_snapshot = nil
		end)

		-- ---- cards -----------------------------------------------------------
		H.step(0.5, function()
			G_reader_settings:saveSetting("lookuppreview_hidden_cards", { ["3"] = true })
			H.lookUpWord("livro")
		end)
		H.step(2, function()
			local row = H.popup().card_container
			H.check("a hidden card is left out", #row.card_order == 2 and row.next_index == PAGE_TRANSLATION, table.concat(row.card_order, ","))

			-- ---- title: the card's name opens the list of cards -------------
			local title = H.findButton("Choose which card to show")
			H.check("the card's title is its name, with ▾", title and title.text == "Dictionary ▾", title and title.text)
			local dictionary_payload = plugin:getPagePayload(plugin.current_state, PAGE_DICTIONARY, true)
			H.check("the word moves to the subtitle, with its dictionary", dictionary_payload.subtitle:find("livro · ", 1, true) == 1, dictionary_payload.subtitle)
			local card_buttons = select(2, table.concat(H.buttonHints(), "|"):gsub("Choose which card to show", ""))
			H.check("there is no ☰ button any more: only the title chooses cards", card_buttons == 1, card_buttons)
			H.tapButton("Choose which card to show")
		end)
		H.step(0.5, function()
			local menu = H.popup() and H.popup().page_menu
			H.check("tapping the title opens the list of cards", menu ~= nil and table.concat(menu.cards, ",") == "1,2", menu and table.concat(menu.cards, ","))
			local title_dimen = H.findButton("Choose which card to show").dimen
			H.check("below the title, on its left", menu and math.abs(menu.visible_dimen.x - title_dimen.x) <= 2, menu and (menu.visible_dimen.x .. " vs " .. title_dimen.x))
			H.popup():closePageMenu()
			G_reader_settings:saveSetting("lookuppreview_hidden_cards", { ["2"] = true, ["3"] = true })
			plugin:reopenCarousel()
		end)
		H.step(0.5, function()
			local only = H.findButton("Choose which card to show")
			H.check("with one card shown, the title opens nothing", only == nil, only and only.text)
			G_reader_settings:saveSetting("lookuppreview_hidden_cards", { ["3"] = true })
			plugin:setSidePreviewMode("tabs")
			plugin:reopenCarousel()
		end)
		H.step(0.5, function()
			H.check("with tabs, no title: the tabs name the cards", H.findButton("Choose which card to show") == nil)
			plugin:setSidePreviewMode("full_cards")
			plugin:reopenCarousel()
		end)
		H.step(0.5, function()
			plugin:switchToPage(PAGE_TRANSLATION)
		end)
		H.step(1, function()
			local x, y = center()
			H.gesture("swipe", x, y, { direction = "west", distance = 200 })
		end)
		H.step(0.5, function()
			H.check("swiping past the last card shown stays", H.popup().active_index == PAGE_TRANSLATION, H.popup().active_index)
			H.closeCarousel()
			local native_called = false
			local original = plugin.original_highlight_lookupWikipedia
			plugin.original_highlight_lookupWikipedia = function()
				native_called = true
			end
			ui.highlight:lookupWikipedia()
			plugin.original_highlight_lookupWikipedia = original
			H.check("and its action is left to KOReader", native_called and H.popup() == nil)
			G_reader_settings:delSetting("lookuppreview_hidden_cards")
			G_reader_settings:saveSetting("lookuppreview_card_order", { 2, 1, 3 })
			H.lookUpWord("livro")
		end)
		H.step(2, function()
			local row = H.popup().card_container
			H.check("the cards follow the order chosen", table.concat(row.card_order, ",") == "2,1,3", table.concat(row.card_order, ","))
			H.check("the dictionary's neighbours follow it", row.prev_index == PAGE_TRANSLATION and row.next_index == PAGE_WIKIPEDIA)
			H.popup():showPageMenu()
			local menu = H.popup().page_menu
			H.check("and so does the card menu", menu and table.concat(menu.cards, ",") == "2,1,3")
			H.popup():closePageMenu()
			G_reader_settings:delSetting("lookuppreview_card_order")
			H.menuItem("Content", "Cards", "Open on the last card used").callback()
			plugin:switchToPage(PAGE_WIKIPEDIA)
		end)
		H.step(1, function()
			H.closeCarousel()
		end)
		H.step(0.5, function()
			H.lookUpWord("casa")
		end)
		H.step(2, function()
			H.check("with \"last card used\", a lookup opens on the card it was closed on", H.popup() and H.popup().active_index == PAGE_WIKIPEDIA)
			H.check("loading it", H.status(PAGE_WIKIPEDIA) == "done", H.status(PAGE_WIKIPEDIA))
			H.menuItem("Content", "Cards", "Open on the dictionary card").callback()
			-- Hiding the card shown, as Show and order cards does.
			plugin:switchToPage(PAGE_DICTIONARY)
			G_reader_settings:saveSetting("lookuppreview_hidden_cards", { ["1"] = true })
			plugin:reopenCarousel()
		end)
		H.step(1, function()
			H.check("hiding the card shown shows the next one", H.popup().active_index == PAGE_TRANSLATION, H.popup().active_index)
			H.check("loaded", H.status(PAGE_TRANSLATION) == "done", H.status(PAGE_TRANSLATION))
			G_reader_settings:delSetting("lookuppreview_hidden_cards")
			plugin:reopenCarousel()
			plugin:switchToPage(PAGE_WIKIPEDIA)
		end)
		H.step(0.5, function()

			-- ---- keys --------------------------------------------------------
			H.key("Left")
		end)
		H.step(0.5, function()
			H.check("Left goes to the previous card", H.popup().active_index == PAGE_TRANSLATION, H.popup().active_index)
			H.key("Left")
		end)
		H.step(0.5, function()
			H.check("and again", H.popup().active_index == PAGE_DICTIONARY, H.popup().active_index)
			H.key("Right")
		end)
		H.step(0.5, function()
			H.check("Right goes to the next card", H.popup().active_index == PAGE_TRANSLATION, H.popup().active_index)
			H.closeCarousel()
			ui.dictionary:showDict("palavra", longResults())
		end)
		H.step(1, function()
			H.key("RPgFwd")
		end)
		H.step(0.5, function()
			H.check("a page turn button scrolls the card", H.activePage() == 2, H.activePage())
			H.key("RPgBack")
		end)
		H.step(0.5, function()
			H.check("and back", H.activePage() == 1, H.activePage())
			H.closeCarousel()

			-- ---- results: the list that drops from the subtitle --------------
			ui.dictionary:showDict("palavra", manyResults(2))
		end)
		H.step(1, function()
			H.check("the card is compact", cardHeight() == compact, cardHeight())
			H.tapButton(RESULTS_HINT)
		end)
		local subtitle_dimen
		H.step(0.5, function()
			local menu = plugin.language_menu
			local subtitle = H.findButton(RESULTS_HINT)
			subtitle_dimen = subtitle and subtitle.dimen
			H.check("tapping the subtitle drops the list of results from it", menu ~= nil and menu.items ~= nil and #menu.items == 2, menu and menu.items and #menu.items)
			H.check("not KOReader's menu", menu and menu.item_table == nil)
			H.check("the result shown is marked", menu and menu.items[1].active and not menu.items[2].active)
			local area = menu and menu.visible_dimen
			H.check("on the subtitle's left, below it", area and subtitle_dimen and math.abs(area.x - subtitle_dimen.x) <= 2 and area.y >= subtitle_dimen.y + subtitle_dimen.h, area and subtitle_dimen and string.format("%d,%d vs %d,%d", area.x, area.y, subtitle_dimen.x, subtitle_dimen.y))
			local card = cardBounds()
			H.check("inside the card, when it fits there", area and area.y + area.h <= card.y + card.h, area and string.format("%d > %d", area.y + area.h, card.y + card.h))
			H.check("with no pages", menu and menu.page_count == 1, menu and menu.page_count)
			-- A real tap on the second result.
			H.gesture("tap", area.x + math.floor(area.w / 2), area.y + menu.border_size + math.floor(PAGE_MENU_ITEM_HEIGHT * 1.5))
		end)
		H.step(0.5, function()
			H.check("tapping a result shows it", plugin.current_state.dictionary_index == 2, plugin.current_state.dictionary_index)
			H.check("and closes the list", plugin.language_menu == nil)
			H.closeCarousel()
			ui.dictionary:showDict("palavra", manyResults(30))
		end)
		H.step(1, function()
			H.tapButton(RESULTS_HINT)
		end)
		H.step(0.5, function()
			local menu = plugin.language_menu
			local area = menu and menu.visible_dimen
			local card = cardBounds()
			H.check("many results cross the edge of a compact card", area and (area.y + area.h > card.y + card.h or area.y < card.y), area and string.format("%d+%d, card %d+%d", area.y, area.h, card.y, card.h))
			H.check("staying inside the screen", area and area.y >= 0 and area.y + area.h <= Screen:getHeight(), area and string.format("%d+%d", area.y, area.h))
			H.check("taking at most 60% of its height", area and area.h <= math.floor(Screen:getHeight() * 0.6), area and area.h)
			H.check("a page at a time", menu and menu.page_count > 1 and menu.page == 1, menu and (menu.page_count .. " pages"))
			H.check("as wide as the card at most", area and area.w <= H.popup().card_width, area and area.w)
			menu:dismiss()
			H.closeCarousel()
			ui.dictionary:showDict("palavra", manyResults(3, string.rep("Very long dictionary name ", 6)))
		end)
		H.step(1, function()
			H.tapButton(RESULTS_HINT)
		end)
		H.step(0.5, function()
			local area = plugin.language_menu and plugin.language_menu.visible_dimen
			local card = cardBounds()
			local left = area and area.x - card.x
			local right = area and (card.x + card.w) - (area.x + area.w)
			H.check("long items keep the list off the card's sides", area and left >= 10 and right >= 10, area and string.format("left %d, right %d", left, right))
			H.check("as far from either side", area and math.abs(left - right) <= 2, area and string.format("left %d, right %d", left, right))
			plugin.language_menu:dismiss()
			H.closeCarousel()
			ui.dictionary:showDict("palavra", manyResults(30))
		end)
		H.step(1, function()
			H.tapButton(RESULTS_HINT)
		end)
		H.step(0.5, function()
			local area = plugin.language_menu.visible_dimen
			-- The right third of the pager's row turns the page.
			H.gesture("tap", area.x + area.w - 5, area.y + area.h - math.floor(PAGE_MENU_ITEM_HEIGHT / 2))
		end)
		H.step(0.5, function()
			local menu = plugin.language_menu
			H.check("the pager's › shows the next page", menu and menu.page == 2, menu and menu.page)
			H.gesture("tap", menu.visible_dimen.x + 5, menu.visible_dimen.y + menu.visible_dimen.h - math.floor(PAGE_MENU_ITEM_HEIGHT / 2))
		end)
		H.step(0.5, function()
			local menu = plugin.language_menu
			H.check("and ‹ the previous one", menu and menu.page == 1, menu and menu.page)
			menu:dismiss()
			plugin:switchDictionaryResult(25)
		end)
		H.step(0.5, function()
			H.tapButton(RESULTS_HINT)
		end)
		H.step(0.5, function()
			local menu = plugin.language_menu
			local expected = menu and (math.floor(24 / menu.rows_per_page) + 1)
			H.check("it opens on the page of the result shown", menu and menu.page == expected, menu and string.format("%d (expected %d)", menu.page, expected))
			-- A tap outside closes it, and nothing else.
			H.gesture("tap", 2, 2)
		end)
		H.step(0.5, function()
			H.check("a tap outside closes it", plugin.language_menu == nil)
			H.check("leaving the card open", H.popup() ~= nil)
			H.closeCarousel()
			H.lookUpWord("casa")
		end)
		H.step(2, function()
			plugin:switchToPage(PAGE_WIKIPEDIA)
		end)
		H.step(1, function()
			H.tapButton("Choose the Wikipedia language")
		end)
		H.step(0.5, function()
			local menu = plugin.language_menu
			local button = H.findButton("Choose the Wikipedia language")
			local area = menu and menu.visible_dimen
			H.check("the Wikipedia language drops from its button", menu and menu.items and area and button and area.y + area.h <= button.dimen.y, area and button and string.format("%d+%d vs %d", area.y, area.h, button.dimen.y))
			H.check("marking the language used", menu and activeText(menu):find("(en)", 1, true) ~= nil, menu and activeText(menu))
			menu:dismiss()
			H.closeCarousel()

			-- ---- keys in the lists -------------------------------------------
			ui.dictionary:showDict("palavra", manyResults(30))
		end)
		H.step(1, function()
			H.tapButton(RESULTS_HINT)
		end)
		H.step(0.5, function()
			local menu = plugin.language_menu
			H.check("with touch, no selection is shown until a key", menu and not menu.show_focus)
			H.key("Down")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("the first key shows the selection, on the result shown", menu and menu.show_focus and menu.focus == 1, menu and tostring(menu.focus))
			H.key("Down")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("Down moves it", menu and menu.focus == 2, menu and tostring(menu.focus))
			H.key("Up")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("Up moves it back", menu and menu.focus == 1, menu and tostring(menu.focus))
			H.key("Up")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("and stays on the first item of the first page", menu and menu.focus == 1 and menu.page == 1, menu and string.format("%d on page %d", menu.focus, menu.page))
			H.key("RPgFwd")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("a page turn button shows the next page", menu and menu.page == 2 and menu.focus == 1, menu and string.format("%d on page %d", menu.focus, menu.page))
			H.key("Right")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("and so does Right", menu and menu.page == 3, menu and menu.page)
			H.key("Left")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("Left the previous one", menu and menu.page == 2, menu and menu.page)
			H.key("Up")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("Up from the top of a page goes on to the bottom of the previous one", menu and menu.page == 1 and menu.focus == menu.rows_per_page, menu and string.format("%d on page %d", menu.focus, menu.page))
			H.key("Down")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("and Down from the bottom to the top of the next one", menu and menu.page == 2 and menu.focus == 1, menu and string.format("%d on page %d", menu.focus, menu.page))
			H.key("Press")
		end)
		H.step(0.5, function()
			H.check("Press chooses the item selected", plugin.current_state.dictionary_index > 1 and plugin.language_menu == nil, plugin.current_state.dictionary_index)
			H.tapButton(RESULTS_HINT)
		end)
		H.step(0.5, function()
			H.key("Back")
		end)
		H.step(0.3, function()
			H.check("Back closes the list", plugin.language_menu == nil)
			H.check("leaving the card open", H.popup() ~= nil)

			-- ---- a disabled item (enabled_func) ------------------------------
			plugin.dropdown_choice = nil
			plugin:showCardMenu({
				{ text = "Disabled", enabled_func = function() return false end, callback = function() plugin.dropdown_choice = "disabled" end },
				{ text = "Enabled", enabled_func = function() return true end, callback = function() plugin.dropdown_choice = "enabled" end },
			})
		end)
		H.step(0.5, function()
			local menu = plugin.language_menu
			H.check("enabled_func returning false disables the item", menu and menu.items[1].enabled == false, menu and tostring(menu.items[1].enabled))
			H.check("and only that one", menu and menu.items[2].enabled ~= false)
			tapMenuItem(menu, 1)
		end)
		H.step(0.3, function()
			H.check("tapping a disabled item does nothing", plugin.dropdown_choice == nil and plugin.language_menu ~= nil, plugin.dropdown_choice)
			H.key("Down")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("the selection skips it", menu and menu.focus == 2, menu and tostring(menu.focus))
			H.key("Up")
		end)
		H.step(0.3, function()
			local menu = plugin.language_menu
			H.check("also going up", menu and menu.focus == 2, menu and tostring(menu.focus))
			H.key("Press")
		end)
		H.step(0.3, function()
			H.check("Press chooses the one that can be chosen", plugin.dropdown_choice == "enabled", plugin.dropdown_choice)
			plugin.dropdown_choice = nil
			H.closeCarousel()
			H.finish()
		end)
	end)
end
