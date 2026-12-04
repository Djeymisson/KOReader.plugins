return function(ctx)
	setmetatable(ctx, { __index = _G })
	setfenv(1, ctx)

	local function messagePayload(title, subtitle, message, page_type, subtitle_callback)
		return {
			page_type = page_type,
			title = title,
			subtitle = subtitle or "",
			subtitle_callback = subtitle_callback,
			html_body = '<p class="lp-muted">' .. htmlEscape(message or _("Loading…")) .. "</p>",
			css = FALLBACK_CSS,
		}
	end

	local function textPayload(title, subtitle, text, page_type, subtitle_callback)
		return {
			page_type = page_type,
			title = title,
			subtitle = subtitle or "",
			subtitle_callback = subtitle_callback,
			html_body = plainTextToHtml(text or ""),
			css = FALLBACK_CSS,
		}
	end

	local function addDictionaryRuntimeFields(plugin, payload, state)
		payload = copyTable(payload)

		if getLoadStatus(state, PAGE_DICTIONARY) == LOAD_DONE and state.preview_count and state.preview_count > 1 then
			payload.subtitle_callback = function(anchor)
				return plugin:showDictionaryMenu(state, anchor)
			end
		end

		payload.dictionary_buttons =
			plugin:buildDictionaryButtons(state, state.dictionary_search_text or state.search_text or "")
		payload.link_callback = function(link)
			return plugin:followDictionaryLink(state, link)
		end

		return payload
	end

	local function getDictionaryPayload(plugin, state, is_active)
		local status, message = getLoadStatus(state, PAGE_DICTIONARY)
		local payload
		if status == LOAD_IDLE then
			-- An idle active card is looked up right away (scheduleCardLoad).
			payload = plugin:makeLoadingPayload(
				_("Dictionary"),
				is_active and _("Looking up the dictionary…") or _("Swipe to open the dictionary."),
				PAGE_DICTIONARY
			)
		elseif status == LOAD_LOADING then
			payload = plugin:makeLoadingPayload(_("Dictionary"), _("Looking up the dictionary…"), PAGE_DICTIONARY)
		elseif status == LOAD_ERROR or (status == LOAD_EMPTY and not state.dictionary_payload) then
			payload = textPayload(_("Dictionary"), state.search_text, message or _("No definition found."), PAGE_DICTIONARY)
		else
			payload = state.dictionary_payload
				or plugin:makeLoadingPayload(_("Dictionary"), _("No definition found."), PAGE_DICTIONARY)
		end

		if not is_active then
			return payload
		end

		return addDictionaryRuntimeFields(plugin, payload, state)
	end

	local function manualTranslationPayload(plugin, state, label, message)
		local payload = plugin:makeLoadingPayload(_("Translate"), message, PAGE_TRANSLATION)
		payload.card_buttons = plugin:buildTranslationManualLoadButtons(state, label)
		return payload
	end

	local function getTranslationPayload(plugin, state, is_active)
		local status, message = getLoadStatus(state, PAGE_TRANSLATION)

		if (status == LOAD_DONE or status == LOAD_EMPTY) and state.translation_payload then
			if not is_active then
				return state.translation_payload
			end

			local payload = copyTable(state.translation_payload)
			payload.card_buttons = plugin:buildTranslationButtons(state)
			return payload
		end

		if status == LOAD_LOADING then
			local payload = plugin:makeLoadingPayload(
				_("Translate"),
				_("Querying translation service…"),
				PAGE_TRANSLATION
			)
			if is_active then
				payload.card_buttons = plugin:buildTranslationLoadingButtons()
			end
			return payload
		end

		if status == LOAD_ERROR then
			local payload = textPayload(_("Translate"), state.search_text, message, PAGE_TRANSLATION)
			if is_active then
				payload.card_buttons = plugin:buildTranslationManualLoadButtons(state, _("Retry"), true)
			end
			return payload
		end

		if is_active then
			if plugin:useManualOnlineCardLoading() then
				return manualTranslationPayload(
					plugin,
					state,
					_("Load"),
					_("Tap Load to query the translation service.")
				)
			end
			return plugin:makeLoadingPayload(_("Translate"), _("Querying translation service…"), PAGE_TRANSLATION)
		end

		return plugin:makeLoadingPayload(_("Translate"), _("Swipe to open translation."), PAGE_TRANSLATION)
	end

	local function getWikipediaLanguageCallback(plugin, state)
		return function(anchor)
			return plugin:showWikipediaLanguageMenu(state, anchor)
		end
	end

	local function manualWikipediaPayload(plugin, state, label, message)
		local payload = plugin:makeLoadingPayload(_("Wikipedia"), message, PAGE_WIKIPEDIA)
		payload.subtitle_callback = getWikipediaLanguageCallback(plugin, state)
		payload.card_buttons = plugin:buildWikipediaManualLoadButtons(state, label)
		return payload
	end

	local function addWikipediaLanguageButton(plugin, payload, state)
		payload.card_buttons = plugin:buildWikipediaLanguageButton(state)
		return payload
	end

	local function getWikipediaPayload(plugin, state, is_active)
		local status, message = getLoadStatus(state, PAGE_WIKIPEDIA)

		if status == LOAD_DONE and state.wikipedia_payload then
			if not is_active then
				return state.wikipedia_payload
			end

			local payload = copyTable(state.wikipedia_payload)
			payload.card_buttons = plugin:buildWikipediaButtons(state)
			return payload
		end

		if status == LOAD_LOADING then
			local payload = plugin:makeLoadingPayload(
				_("Wikipedia"),
				_("Querying Wikipedia…"),
				PAGE_WIKIPEDIA
			)
			payload.subtitle_callback = getWikipediaLanguageCallback(plugin, state)
			if is_active then
				payload.card_buttons = plugin:buildWikipediaLoadingButtons(state)
			end
			return payload
		end

		-- Nothing found and a failed lookup both offer another language and Retry.
		if status == LOAD_ERROR or status == LOAD_EMPTY then
			local payload = textPayload(
				_("Wikipedia"),
				state.search_text,
				message,
				PAGE_WIKIPEDIA,
				getWikipediaLanguageCallback(plugin, state)
			)

			if is_active then
				payload.card_buttons = plugin:buildWikipediaManualLoadButtons(state, _("Retry"), true)
			end
			return payload
		end

		if is_active then
			if plugin:useManualOnlineCardLoading() then
				return manualWikipediaPayload(plugin, state, _("Load"), _("Tap Load to query Wikipedia."))
			end

			local payload = plugin:makeLoadingPayload(_("Wikipedia"), _("Querying Wikipedia…"), PAGE_WIKIPEDIA)
			payload.subtitle_callback = getWikipediaLanguageCallback(plugin, state)
			return addWikipediaLanguageButton(plugin, payload, state)
		end

		return plugin:makeLoadingPayload(_("Wikipedia"), _("Swipe to open Wikipedia."), PAGE_WIKIPEDIA)
	end

	function LookupPreview:makeLoadingPayload(title, message, page_type)
		local subtitle = self.current_state and self.current_state.search_text or ""
		return messagePayload(title, subtitle, message, page_type)
	end

	function LookupPreview:getPagePayload(state, index, is_active)
		state = state or self.current_state or {}
		if is_active == nil then
			is_active = true
		end

		if index == PAGE_DICTIONARY then
			return getDictionaryPayload(self, state, is_active)
		elseif index == PAGE_TRANSLATION then
			return getTranslationPayload(self, state, is_active)
		elseif index == PAGE_WIKIPEDIA then
			return getWikipediaPayload(self, state, is_active)
		end

		return self:makeLoadingPayload(_("Lookup"), _("No content."))
	end
end
