return function(ctx)
	setmetatable(ctx, { __index = _G })
	setfenv(1, ctx)

	local function runCallback(callback)
		if callback then
			return callback()
		end
		return true
	end

	local function tapEvent(name, dimen)
		return {
			[name] = {
				GestureRange:new({
					ges = "tap",
					range = dimen,
				}),
			},
		}
	end

	local function holdGesture(dimen)
		return {
			GestureRange:new({
				ges = "hold",
				range = dimen,
			}),
		}
	end

	-- The note shown by holding a button, saying what it does. It sits next to
	-- the card (above it, or below when there is no room above) and stays for a
	-- few seconds after the finger is lifted. It is a toast, so it never takes
	-- the input meant for the card, but unlike a Notification it is not closed by
	-- the release of the hold: only by a tap, a swipe, a key, or its timeout.
	local ButtonHint = InputContainer:extend({
		text = nil,
		anchor = nil, -- what the hint is about: the button's area (only used for the height when there is no room next to the card)
		bounds = nil, -- the card's area, which the hint is centred on
		timeout = BUTTON_HINT_TIMEOUT,
		toast = true,
	})

	function ButtonHint:init()
		local margin = math.max(Size.margin.default, Screen:scaleBySize(8)) -- from the screen edge
		local padding = Size.padding.default
		local screen_width = Screen:getWidth()
		local screen_height = Screen:getHeight()
		local max_width = screen_width - 2 * (margin + padding)

		local label = TextWidget:new({ text = self.text, face = HINT_FACE })
		if label:getSize().w > max_width then
			label:free()
			label = TextBoxWidget:new({ text = self.text, face = HINT_FACE, width = max_width, alignment = "center" })
		end

		self.frame = FrameContainer:new({
			background = Blitbuffer.COLOR_WHITE,
			bordersize = Size.border.window,
			radius = Size.radius.window,
			margin = 0,
			padding = padding,
			label,
		})
		local size = self.frame:getSize()

		local anchor = self.anchor or self.bounds or Geom:new({ x = 0, y = 0, w = screen_width, h = screen_height })
		local bounds = self.bounds or anchor
		local x = bounds.x + math.floor((bounds.w - size.w) / 2)
		x = math.max(margin, math.min(x, screen_width - size.w - margin))
		local y
		if bounds.y - BUTTON_HINT_GAP - size.h >= margin then
			y = bounds.y - BUTTON_HINT_GAP - size.h
		elseif bounds.y + bounds.h + BUTTON_HINT_GAP + size.h <= screen_height - margin then
			y = bounds.y + bounds.h + BUTTON_HINT_GAP
		else
			y = math.max(margin, anchor.y - BUTTON_HINT_GAP - size.h)
		end

		self.dimen = Geom:new({ x = x, y = y, w = size.w, h = size.h })
	end

	function ButtonHint:paintTo(bb)
		self.frame:paintTo(bb, self.dimen.x, self.dimen.y)
	end

	function ButtonHint:onShow()
		UIManager:setDirty(self, function()
			return "ui", self.dimen
		end)
		self.timeout_func = function()
			self.timeout_func = nil
			UIManager:close(self)
		end
		UIManager:scheduleIn(self.timeout, self.timeout_func)
		return true
	end

	function ButtonHint:onCloseWidget()
		if self.timeout_func then
			UIManager:unschedule(self.timeout_func)
			self.timeout_func = nil
		end
		if ButtonHint.current == self then
			ButtonHint.current = nil
		end
		UIManager:setDirty(nil, function()
			return "ui", self.dimen
		end)
	end

	-- The hold that shows the hint ends with hold_release, and moving the finger
	-- while holding sends hold_pan: neither dismisses it. Any other input does.
	local HOLD_GESTURES = { touch = true, hold = true, hold_pan = true, hold_release = true }

	function ButtonHint:onGesture(ev)
		if not (ev and HOLD_GESTURES[ev.ges]) then
			UIManager:close(self)
		end
		return false
	end

	function ButtonHint:onKeyPress()
		UIManager:close(self)
		return false
	end

	function ButtonHint:onKeyRepeat()
		return false
	end

	-- Shows what a button does, centred on the active card of `popup` and just
	-- above it (or below). `anchor` is the button's area.
	local function showButtonHint(hint, anchor, popup, timeout)
		if hint and hint ~= "" then
			if ButtonHint.current then
				UIManager:close(ButtonHint.current)
			end
			local bounds = popup and popup.visible_dimen
			if bounds and popup.card_width then
				-- The row spans the screen, but the active card is the centred part of it.
				bounds = Geom:new({
					x = bounds.x + math.floor((bounds.w - popup.card_width) / 2),
					y = bounds.y,
					w = popup.card_width,
					h = bounds.h,
				})
			end
			ButtonHint.current = ButtonHint:new({
				text = hint,
				anchor = anchor,
				bounds = bounds,
				timeout = timeout,
			})
			UIManager:show(ButtonHint.current)
		end
		return true
	end

	local function clamp(value, min_value, max_value)
		return math.max(min_value, math.min(max_value, value))
	end

	local function makeTextLabel(text, face, max_width, bold)
		return TextWidget:new({
			text = text or "",
			face = face,
			bold = bold and true or false,
			max_width = math.max(1, max_width or 1),
		})
	end

	local BUTTON_ROW_SAFETY_WIDTH = math.max(1, Screen:scaleBySize(2))
	-- What tapping the clickable subtitle of each card does, unless the payload says otherwise.
	local SUBTITLE_HINTS = {
		[PAGE_DICTIONARY] = _("Choose which dictionary result to show"),
		[PAGE_TRANSLATION] = _("Choose the language to translate into"),
		[PAGE_WIKIPEDIA] = _("Choose the Wikipedia language"),
	}
	local BASE_TAB_HEIGHT = SIDE_TAB_HEIGHT or HEADER_MENU_HEIGHT or Screen:scaleBySize(28)
	local TAB_TOUCH_HEIGHT = BASE_TAB_HEIGHT + math.max(2, Screen:scaleBySize(6))
	local TAB_TOUCH_PADDING_H = (SIDE_TAB_PADDING_H or 0) + math.max(2, Screen:scaleBySize(4))
	local TAB_TOUCH_PADDING_V = (SIDE_TAB_PADDING_V or 0) + math.max(1, Screen:scaleBySize(1))
	local TAB_INACTIVE_TOP_OFFSET = math.max(1, Screen:scaleBySize(3))
	local TAB_CARD_JOIN_GAP = math.max(1, Screen:scaleBySize(1))
	local TAB_LABEL_FACE = Font:getFace("cfont", math.max(14, HEADER_MENU_FONT_SIZE or UI_FONT_SIZE or 20))
	local TAB_COMPACT_MIN_WIDTH = math.max(Screen:scaleBySize(58), Screen:scaleBySize(1))
	local TAB_COMPACT_EXTRA_PADDING_H = Screen:scaleBySize(14)
	local TAB_LABEL_MAX_WIDTH = Screen:scaleBySize(180)
	local SHADOW_BAYER8 = {
		{ 0, 32, 8, 40, 2, 34, 10, 42 },
		{ 48, 16, 56, 24, 50, 18, 58, 26 },
		{ 12, 44, 4, 36, 14, 46, 6, 38 },
		{ 60, 28, 52, 20, 62, 30, 54, 22 },
		{ 3, 35, 11, 43, 1, 33, 9, 41 },
		{ 51, 19, 59, 27, 49, 17, 57, 25 },
		{ 15, 47, 7, 39, 13, 45, 5, 37 },
		{ 63, 31, 55, 23, 61, 29, 53, 21 },
	}

	local function roundedRectDistance(x, y, width, height, radius)
		local half_width = width / 2
		local half_height = height / 2
		radius = math.max(0, math.min(radius or 0, half_width, half_height))
		local qx = math.abs(x - half_width) - (half_width - radius)
		local qy = math.abs(y - half_height) - (half_height - radius)
		local outside_x = math.max(qx, 0)
		local outside_y = math.max(qy, 0)
		return math.sqrt(outside_x * outside_x + outside_y * outside_y)
			+ math.min(math.max(qx, qy), 0)
			- radius
	end

	local CardShadow = WidgetContainer:extend({
		width = 0,
		height = 0,
		radius = 0,
		shadow_width = CARD_SHADOW_WIDTH,
		shadow_overlap = CARD_SHADOW_OVERLAP,
	})

	function CardShadow:_freeBuffers()
		if self._right_bb then
			self._right_bb:free()
			self._right_bb = nil
		end
		if self._bottom_bb then
			self._bottom_bb:free()
			self._bottom_bb = nil
		end
		self._cache_key = nil
	end

	function CardShadow:free()
		self:_freeBuffers()
	end

	function CardShadow:_ensureBuffers(bb)
		local width = math.max(1, self.width or 1)
		local height = math.max(1, self.height or 1)
		local shadow_width = math.max(1, self.shadow_width or CARD_SHADOW_WIDTH)
		local overlap = math.max(0, math.min(shadow_width - 1, self.shadow_overlap or CARD_SHADOW_OVERLAP))
		local radius = math.max(0, math.min(self.radius or 0, width / 2, height / 2))
		local bottom_width = width + shadow_width - overlap
		local night = Screen.night_mode
		local inv = bb.getInverse and bb:getInverse() == 1
		local render_inv = inv and not (night and Device.isAndroid and Device:isAndroid())
		local cache_key = table.concat({
			tostring(width),
			tostring(height),
			tostring(shadow_width),
			tostring(overlap),
			tostring(radius),
			tostring(night),
			tostring(render_inv),
		}, ":")
		if self._cache_key == cache_key and self._right_bb and self._bottom_bb then
			return
		end

		self:_freeBuffers()
		self._cache_key = cache_key

		local shadow_value = render_inv and 0x00 or (night and 0xFF or 0x00)
		local base_strength = night and 1.0 or 0.5
		local peak_level = night and 1.0 or 0.62
		local bump_width = 0.18
		local function baseFraction(t)
			if night then
				return t < 0.5 and (1 - 0.8 * t) or 0.6 * (1 - (t - 0.5) * 2) ^ 2
			end
			return 1 - t
		end
		local function shadowLevel(pos)
			local t = (pos + 0.5) / shadow_width
			local original_level = base_strength * baseFraction(t)
			local visible_start = overlap / shadow_width
			local bump
			if t <= visible_start then
				bump = 1
			else
				local distance = (t - visible_start) / bump_width
				bump = distance < 1 and 0.5 * (1 + math.cos(math.pi * distance)) or 0
			end
			return (original_level + bump * (peak_level - original_level)) * 255
		end

		self._right_bb = Blitbuffer.new(shadow_width, height, Blitbuffer.TYPE_BBRGB32)
		for x = 0, shadow_width - 1 do
			local column = (x % 8) + 1
			for y = 0, height - 1 do
				local level
				if radius > 0 then
					local distance = roundedRectDistance(width - overlap + x, y, width, height, radius)
					local shadow_pos = overlap + distance
					level = shadow_pos >= 0 and shadow_pos < shadow_width and shadowLevel(shadow_pos) or 0
				else
					level = shadowLevel(x)
				end
				local threshold = (SHADOW_BAYER8[column][(y % 8) + 1] + 0.5) * 4
				local alpha = level > threshold and 255 or 0
				self._right_bb:setPixel(x, y, Blitbuffer.ColorRGB32(shadow_value, shadow_value, shadow_value, alpha))
			end
		end
		self._right_bb:setInverse(render_inv and 1 or 0)

		self._bottom_bb = Blitbuffer.new(bottom_width, shadow_width, Blitbuffer.TYPE_BBRGB32)
		for y = 0, shadow_width - 1 do
			local bottom_level = shadowLevel(y)
			local row = (y % 8) + 1
			for x = 0, bottom_width - 1 do
				local level
				if radius > 0 then
					if y < overlap and x >= width - overlap then
						level = 0
					else
						local distance = roundedRectDistance(x, height - overlap + y, width, height, radius)
						local shadow_pos = overlap + distance
						level = shadow_pos >= 0 and shadow_pos < shadow_width and shadowLevel(shadow_pos) or 0
					end
				else
					level = bottom_level
					if y < overlap and x >= width - overlap then
						level = 0
					elseif x >= width then
						level = math.min(level, shadowLevel(overlap + x - width))
					end
				end
				local threshold = (SHADOW_BAYER8[(x % 8) + 1][row] + 0.5) * 4
				local alpha = level > threshold and 255 or 0
				self._bottom_bb:setPixel(x, y, Blitbuffer.ColorRGB32(shadow_value, shadow_value, shadow_value, alpha))
			end
		end
		self._bottom_bb:setInverse(render_inv and 1 or 0)
	end

	function CardShadow:_alphaBlitClipped(bb, source, x, y)
		local source_x, source_y = 0, 0
		local width, height = source:getWidth(), source:getHeight()
		if x < 0 then
			source_x = -x
			width = width - source_x
			x = 0
		end
		if y < 0 then
			source_y = -y
			height = height - source_y
			y = 0
		end
		width = math.min(width, bb:getWidth() - x)
		height = math.min(height, bb:getHeight() - y)
		if width > 0 and height > 0 then
			bb:alphablitFrom(source, x, y, source_x, source_y, width, height)
		end
	end

	function CardShadow:paintTo(bb, x, y)
		self:_ensureBuffers(bb)
		local width = math.max(1, self.width or 1)
		local height = math.max(1, self.height or 1)
		local overlap = math.max(0, self.shadow_overlap or CARD_SHADOW_OVERLAP)
		self.dimen = Geom:new({
			x = x,
			y = y,
			w = width + CARD_SHADOW_EXTENT,
			h = height + CARD_SHADOW_EXTENT,
		})
		self:_alphaBlitClipped(bb, self._bottom_bb, x, y + height - overlap)
		self:_alphaBlitClipped(bb, self._right_bb, x + width - overlap, y)
	end

	local function popupShowsCardShadows(popup)
		return popup
			and popup.plugin
			and type(popup.plugin.showCardShadows) == "function"
			and popup.plugin:showCardShadows()
	end

	local function getPopupCardRadius(popup)
		if popup and type(popup.getCardRadius) == "function" then
			return popup:getCardRadius()
		end
		return CARD_RADIUS
	end

	local function getRoundedTabRadius(card_radius)
		if not card_radius or card_radius <= 0 then
			return nil
		end
		return math.max(1, math.min(card_radius, math.floor(TAB_TOUCH_HEIGHT / 2)))
	end

	local LookupCardFrame = FrameContainer:extend({
		square_top_left = false,
	})

	function LookupCardFrame:paintTo(bb, x, y)
		FrameContainer.paintTo(self, bb, x, y)
		if not self.square_top_left or not self.radius or self.radius <= 0 then
			return
		end

		local border_size = math.max(1, self.bordersize or 0)
		local margin = self.margin or 0
		local corner_size = math.max(border_size, math.floor(self.radius + border_size))
		local corner_x = x + margin
		local corner_y = y + margin
		bb:paintRect(corner_x, corner_y, corner_size, corner_size, self.background or Blitbuffer.COLOR_WHITE)
		bb:paintRect(corner_x, corner_y, corner_size, border_size, self.color or CARD_BORDER_COLOR)
		bb:paintRect(corner_x, corner_y, border_size, corner_size, self.color or CARD_BORDER_COLOR)
	end

	local function getTabLabel(page_index)
		return PAGE_TITLES[page_index] or EMPTY_TEXT
	end

	local function getTabLabelWidth(text, active)
		local label = makeTextLabel(text or EMPTY_TEXT, TAB_LABEL_FACE, TAB_LABEL_MAX_WIDTH, active)
		local size = getWidgetSize(label)
		return size and size.w or 0
	end

	local function getCompactTabWidth(text, active)
		local label_width = getTabLabelWidth(text, active)
		local border_size = active and math.max(SIDE_TAB_BORDER_SIZE or 1, CARD_BORDER_SIZE or 1)
			or SIDE_TAB_BORDER_SIZE
		return math.max(
			TAB_COMPACT_MIN_WIDTH,
			label_width + 2 * TAB_TOUCH_PADDING_H + 2 * border_size + TAB_COMPACT_EXTRA_PADDING_H
		)
	end

	local function makeCenteredFrame(label, width, height, padding_h, padding_v, show_parent)
		padding_h = padding_h or 0
		padding_v = padding_v or 0

		return FrameContainer:new({
			show_parent = show_parent,
			bordersize = 0,
			background = Blitbuffer.COLOR_WHITE,
			padding_left = padding_h,
			padding_right = padding_h,
			padding_top = padding_v,
			padding_bottom = padding_v,
			CenterContainer:new({
				dimen = Geom:new({
					w = math.max(1, width - 2 * padding_h),
					h = math.max(1, height - 2 * padding_v),
				}),
				label,
			}),
		})
	end

	HeaderSubtitleButton = InputContainer:extend({
		text = nil,
		face = nil,
		bold = nil,
		width = nil,
		height = nil,
		callback = nil,
		hint = nil,
		show_parent = nil,
	})

	function HeaderSubtitleButton:init()
		local width = self.width or Screen:scaleBySize(240)
		local label = makeTextLabel(self.text, self.face or SUBTITLE_FACE, width, self.bold)
		local label_size = getWidgetSize(label)
		local height = self.height or math.max(1, label_size.h or Screen:scaleBySize(14))

		self.frame = FrameContainer:new({
			show_parent = self.show_parent,
			bordersize = 0,
			background = Blitbuffer.COLOR_WHITE,
			padding = 0,
			label,
		})

		self.dimen = Geom:new({ x = 0, y = 0, w = width, h = height })
		self[1] = self.frame
		self.ges_events = tapEvent("TapHeaderSubtitle", self.dimen)
		if self.hint then
			self.ges_events.HoldHeaderSubtitle = holdGesture(self.dimen)
		end
	end

	-- The callback gets where the subtitle is, for a list to drop from it.
	function HeaderSubtitleButton:onTapHeaderSubtitle()
		if not self.callback then
			return true
		end
		local dimen = self.dimen
		local anchor = Geom:new({ x = dimen.x, y = dimen.y, w = dimen.w, h = dimen.h })
		anchor.align_left = true
		return self.callback(anchor)
	end

	function HeaderSubtitleButton:onHoldHeaderSubtitle()
		return showButtonHint(self.hint, self.dimen, self.show_parent)
	end

	HeaderPageButton = InputContainer:extend({
		text = nil,
		width = nil,
		face = nil,
		bold = nil,
		callback = nil,
		hint = nil,
		show_parent = nil,
	})

	function HeaderPageButton:init()
		local width = self.width or HEADER_MENU_WIDTH
		local label_width = width - 2 * HEADER_MENU_PADDING_H
		local label = makeTextLabel(self.text, self.face or HEADER_BUTTON_FACE, label_width, self.bold ~= false)

		self.frame = makeCenteredFrame(
			label,
			width,
			HEADER_MENU_HEIGHT,
			HEADER_MENU_PADDING_H,
			HEADER_MENU_PADDING_V,
			self.show_parent
		)

		self.dimen = Geom:new({ x = 0, y = 0, w = width, h = HEADER_MENU_HEIGHT })
		self[1] = self.frame
		self.ges_events = tapEvent("TapHeaderPageMenu", self.dimen)
		if self.hint then
			self.ges_events.HoldHeaderPageMenu = holdGesture(self.dimen)
		end
	end

	function HeaderPageButton:onTapHeaderPageMenu()
		return runCallback(self.callback)
	end

	function HeaderPageButton:onHoldHeaderPageMenu()
		return showButtonHint(self.hint, self.dimen, self.show_parent)
	end

	HeaderPageMenuButton = InputContainer:extend({
		icon = "appbar.menu",
		icon_file = nil,
		width = nil,
		height = HEADER_MENU_HEIGHT,
		callback = nil,
		hint = nil,
		show_parent = nil,
	})

	function HeaderPageMenuButton:init()
		local width = self.width or HEADER_MENU_WIDTH
		local height = self.height or HEADER_MENU_HEIGHT
		local icon_size = math.max(1, math.min(DICTIONARY_ICON_SIZE, height))
		local icon_widget
		if self.icon_file then
			icon_widget = IconWidget:new({
				file = self.icon_file,
				width = icon_size,
				height = icon_size,
				alpha = true,
				is_icon = true,
			})
		else
			icon_widget = IconWidget:new({
				icon = self.icon,
				width = icon_size,
				height = icon_size,
				alpha = true,
			})
		end

		self.frame = makeCenteredFrame(
			icon_widget,
			width,
			height,
			HEADER_MENU_PADDING_H,
			HEADER_MENU_PADDING_V,
			self.show_parent
		)

		self.dimen = Geom:new({ x = 0, y = 0, w = width, h = height })
		self[1] = self.frame
		self.ges_events = tapEvent("TapHeaderPageMenu", self.dimen)
		if self.hint then
			self.ges_events.HoldHeaderPageMenu = holdGesture(self.dimen)
		end
	end

	function HeaderPageMenuButton:onTapHeaderPageMenu()
		return runCallback(self.callback)
	end

	function HeaderPageMenuButton:onHoldHeaderPageMenu()
		return showButtonHint(self.hint, self.dimen, self.show_parent)
	end

	CardTabButton = InputContainer:extend({
		text = nil,
		width = nil,
		height = TAB_TOUCH_HEIGHT,
		active = false,
		radius = nil,
		bottom_left_inset = 0,
		left_extension_height = 0,
		callback = nil,
		show_parent = nil,
	})

	function CardTabButton:init()
		local width = self.width or Screen:scaleBySize(80)
		local height = self.height or TAB_TOUCH_HEIGHT
		local border_size = self.active and math.max(SIDE_TAB_BORDER_SIZE or 1, CARD_BORDER_SIZE or 1)
			or SIDE_TAB_BORDER_SIZE
		local radius = self.radius and math.max(0, self.radius) or 0
		self.border_size = border_size
		self.radius = radius
		self.use_top_radius = radius > 0
		self.top_offset = self.active and 0 or TAB_INACTIVE_TOP_OFFSET
		self.frame_height = math.max(1, height - self.top_offset)
		self.content_width = math.max(1, width - 2 * TAB_TOUCH_PADDING_H - 2 * border_size)
		self.content_height = math.max(1, self.frame_height - 2 * TAB_TOUCH_PADDING_V - 2 * border_size)

		self.label = makeTextLabel(self.text or "", TAB_LABEL_FACE, self.content_width, self.active)
		self.border_color = self.active and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_GRAY
		self.frame = FrameContainer:new({
			show_parent = self.show_parent,
			background = Blitbuffer.COLOR_WHITE,
			bordersize = border_size,
			color = self.border_color,
			radius = nil,
			margin = 0,
			padding = 0,
			CenterContainer:new({
				dimen = Geom:new({
					w = math.max(1, width - 2 * border_size),
					h = math.max(1, self.frame_height - 2 * border_size),
				}),
				HorizontalSpan:new({ width = 1 }),
			}),
		})

		if self.active then
			self.bottom_cover = LineWidget:new({
				background = Blitbuffer.COLOR_WHITE,
				dimen = Geom:new({
					w = math.max(1, width - 2 * border_size),
					h = border_size,
				}),
			})
		end

		self.dimen = Geom:new({ x = 0, y = 0, w = width, h = height })
		self[1] = self.frame
		self.ges_events = tapEvent("TapCardTab", self.dimen)
	end

	function CardTabButton:getSize()
		return self.dimen
	end

	function CardTabButton:paintRoundedFrame(bb, x, y, width, frame_height)
		if not self.use_top_radius then
			return
		end

		local border_size = self.border_size or SIDE_TAB_BORDER_SIZE or 1
		local radius =
			math.max(border_size, math.min(self.radius or 0, math.floor(width / 2), math.floor(frame_height / 2)))
		local background = Blitbuffer.COLOR_WHITE
		local paint_rounded_rect = Blitbuffer.isColor8(background) and bb.paintRoundedRect or bb.paintRoundedRectRGB32
		paint_rounded_rect(bb, x, y, width, frame_height, background, radius + border_size)
		bb:paintBorder(
			x,
			y,
			width,
			frame_height,
			border_size,
			self.border_color,
			radius,
			G_reader_settings:nilOrTrue("anti_alias_ui")
		)

		local square_y = y + radius
		local square_height = frame_height - radius
		if square_height > 0 then
			bb:paintRect(x, square_y, width, square_height, background)
			bb:paintRect(x, square_y, border_size, square_height, self.border_color)
			bb:paintRect(x + width - border_size, square_y, border_size, square_height, self.border_color)
			local bottom_left_inset = math.max(0, math.min(width - border_size, self.bottom_left_inset or 0))
			bb:paintRect(
				x + bottom_left_inset,
				y + frame_height - border_size,
				width - bottom_left_inset,
				border_size,
				self.border_color
			)
		end
	end

	function CardTabButton:paintTo(bb, x, y)
		x = x or (self.dimen and self.dimen.x) or 0
		y = y or (self.dimen and self.dimen.y) or 0

		local width = (self.dimen and self.dimen.w) or (self.width or Screen:scaleBySize(80))
		local height = (self.dimen and self.dimen.h) or (self.height or TAB_TOUCH_HEIGHT)
		local top_offset = self.top_offset or 0
		local frame_height = self.frame_height or math.max(1, height - top_offset)

		if self.dimen then
			self.dimen.x = x
			self.dimen.y = y
			self.dimen.w = width
			self.dimen.h = height
		end

		if self.use_top_radius then
			self:paintRoundedFrame(bb, x, y + top_offset, width, frame_height)
		elseif self.frame then
			if self.frame.dimen then
				self.frame.dimen.x = x
				self.frame.dimen.y = y + top_offset
				self.frame.dimen.w = width
				self.frame.dimen.h = frame_height
			end
			self.frame:paintTo(bb, x, y + top_offset)
		end

		local left_extension_height = math.max(0, self.left_extension_height or 0)
		if left_extension_height > 0 then
			local border_size = self.border_size or SIDE_TAB_BORDER_SIZE or 1
			bb:paintRect(x, y + top_offset + frame_height, border_size, left_extension_height, self.border_color)
		end

		if self.bottom_cover then
			local border_size = self.border_size or SIDE_TAB_BORDER_SIZE
			self.bottom_cover.dimen = Geom:new({
				x = x + border_size,
				y = y + top_offset + frame_height - border_size,
				w = math.max(1, width - 2 * border_size),
				h = border_size,
			})
			self.bottom_cover:paintTo(bb, x + border_size, y + top_offset + frame_height - border_size)
		end

		if self.label then
			local label_size = getWidgetSize(self.label)
			local label_width = label_size.w or self.content_width or width
			local label_height = label_size.h or self.content_height or frame_height
			local label_x = x + math.floor((width - label_width) / 2)
			local label_y = y + top_offset + math.floor((frame_height - label_height) / 2)
			self.label:paintTo(bb, label_x, label_y)
		end
	end

	function CardTabButton:onTapCardTab()
		return runCallback(self.callback)
	end

	DictionaryCardButton = InputContainer:extend({
		text = nil,
		bold = true,
		icon = nil,
		icon_file = nil,
		width = nil,
		height = DICTIONARY_BUTTON_HEIGHT,
		icon_width = DICTIONARY_ICON_SIZE,
		icon_height = DICTIONARY_ICON_SIZE,
		callback = nil,
		hint = nil,
		show_parent = nil,
	})

	function DictionaryCardButton:makeLabel(inner_width)
		if self.icon_file then
			return IconWidget:new({
				file = self.icon_file,
				width = self.icon_width,
				height = self.icon_height,
				alpha = true,
				is_icon = true,
			})
		end

		if self.icon then
			return IconWidget:new({
				icon = self.icon,
				width = self.icon_width,
				height = self.icon_height,
				alpha = true,
			})
		end

		return makeTextLabel(self.text, DICTIONARY_BUTTON_FACE, inner_width, self.bold ~= false)
	end

	function DictionaryCardButton:init()
		local width = self.width or Screen:scaleBySize(64)
		local height = self.height or DICTIONARY_BUTTON_HEIGHT
		local padding_h = math.max(1, math.floor(Size.padding.button * 0.55))
		local padding_v = math.max(0, math.floor(Size.padding.button * 0.25))
		local inner_width = math.max(1, width - 2 * padding_h)
		local inner_height = math.max(1, height - 2 * padding_v)
		local label = self:makeLabel(inner_width)

		self.frame = FrameContainer:new({
			show_parent = self.show_parent,
			bordersize = 0,
			background = Blitbuffer.COLOR_WHITE,
			padding_left = padding_h,
			padding_right = padding_h,
			padding_top = padding_v,
			padding_bottom = padding_v,
			CenterContainer:new({
				dimen = Geom:new({ w = inner_width, h = inner_height }),
				label,
			}),
		})

		self.dimen = Geom:new({ x = 0, y = 0, w = width, h = height })
		self[1] = self.frame
		self.ges_events = tapEvent("TapDictionaryButton", self.dimen)
		if self.hint then
			self.ges_events.HoldDictionaryButton = holdGesture(self.dimen)
		end
	end

	-- The callback gets where the button is, for a list to drop from it.
	function DictionaryCardButton:onTapDictionaryButton()
		if not self.callback then
			return true
		end
		local dimen = self.dimen
		local anchor = Geom:new({ x = dimen.x, y = dimen.y, w = dimen.w, h = dimen.h })
		anchor.align_left = true
		return self.callback(anchor)
	end

	function DictionaryCardButton:onHoldDictionaryButton()
		return showButtonHint(self.hint, self.dimen, self.show_parent)
	end

	-- A list that drops from a button of the card: the card's title (the list
	-- of cards) or its subtitle (the dictionary results). It opens below the
	-- button, inside the card when it fits there; when it does not (a compact
	-- card, many items), it crosses the card's edge, below the button or above
	-- it, wherever the screen has room. A list taller than that is shown a page
	-- at a time, with ‹ n/m › at its foot; pinned items (at the start of the
	-- list) stay at the top of every page. An item with sub_items opens them in
	-- its place, under a pinned ‹ row that goes back.
	CardDropdown = InputContainer:extend({
		parent_popup = nil,
		-- { text =, active =, enabled = false (greyed out), separator = (a line
		-- below it), pinned = (on every page), callback =, sub_items = { … } };
		-- fromMenuItems makes them
		-- from the items of KOReader's Menu.
		items = nil,
		anchor_dimen = nil, -- the button's area on screen (align_left: open on its left edge)
		-- Called with the list when it closes itself, and with the list replacing
		-- it when it opens a submenu or goes back.
		close_callback = nil,
		previous = nil, -- the list a submenu goes back to
		-- Keys: the row selected (pinned rows first, then the page's), and
		-- whether it is shown (at once without touch, after a key with it).
		focus = nil,
		show_focus = nil,
		visible_dimen = nil,
		container = nil,
		page = nil,
		rows_per_page = nil,
		page_count = nil,
	})

	local DROPDOWN_ACTIVE_PREFIX = "• "
	local DROPDOWN_INACTIVE_PREFIX = "  "

	local DROPDOWN_BACK_PREFIX = "‹ "
	local DROPDOWN_SUBMENU_SUFFIX = "  ›"

	local function getDropdownItemText(item)
		local text = tostring(item.text or EMPTY_TEXT)
		if item.back then
			return DROPDOWN_BACK_PREFIX .. text
		end
		text = (item.active and DROPDOWN_ACTIVE_PREFIX or DROPDOWN_INACTIVE_PREFIX) .. text
		if item.sub_items then
			text = text .. DROPDOWN_SUBMENU_SUFFIX
		end
		return text
	end

	local function callMenuFunction(fn, item)
		if type(fn) ~= "function" then
			return nil
		end
		local ok, value = pcall(fn, item)
		if not ok then
			return nil
		end
		return value -- false included: enabled_func says so
	end

	-- The items of KOReader's Menu (text or text_func, checked_func,
	-- enabled_func, separator, callback, sub_item_table) as the list's own.
	function CardDropdown.fromMenuItems(menu_items)
		local items = {}
		for index = 1, #(menu_items or {}) do
			local menu_item = menu_items[index]
			local item = {
				text = menu_item.text or callMenuFunction(menu_item.text_func, menu_item) or EMPTY_TEXT,
				active = menu_item.active or callMenuFunction(menu_item.checked_func, menu_item) and true or nil,
				enabled = menu_item.enabled,
				separator = menu_item.separator,
				pinned = menu_item.pinned,
				callback = menu_item.callback,
			}
			if menu_item.enabled_func and callMenuFunction(menu_item.enabled_func, menu_item) == false then
				item.enabled = false
			end
			local sub_items = menu_item.sub_items or menu_item.sub_item_table
			if type(sub_items) == "table" then
				item.sub_items = CardDropdown.fromMenuItems(sub_items)
			end
			items[#items + 1] = item
		end
		return items
	end

	-- How far a list keeps from the card's sides: as far as the card's text, so
	-- that a wide list does not look like a band across the card.
	local DROPDOWN_CARD_INSET = CARD_BORDER_SIZE + CARD_PADDING_H

	-- The area of the card the list belongs to, without its shadow.
	function CardDropdown:getCardBounds()
		local popup = self.parent_popup
		if not (popup and popup.getActiveCardDirtyDimen) then
			return nil
		end
		local dimen = popup:getActiveCardDirtyDimen()
		local row = popup.card_container
		return Geom:new({
			x = dimen.x,
			y = dimen.y,
			w = popup.card_width or (row and row.card_width) or dimen.w,
			h = (row and row.card_height) or dimen.h,
		})
	end

	-- As wide as its longest item (but never narrower than the card menu, nor
	-- wider than the card's text).
	function CardDropdown:getContentWidth(card, border_size)
		local screen_width = Screen:getWidth()
		local max_width = (card and (card.w - 2 * DROPDOWN_CARD_INSET) or (screen_width - 2 * CARD_EDGE_MARGIN))
			- 2 * border_size
		max_width = math.min(max_width, screen_width - 2 * CARD_EDGE_MARGIN - 2 * border_size)

		local widest = 0
		for index = 1, #self.items do
			local item = self.items[index]
			local label = makeTextLabel(getDropdownItemText(item), HEADER_MENU_FACE, max_width, item.active)
			widest = math.max(widest, getWidgetSize(label).w or 0)
			label:free()
		end

		return math.max(1, math.min(max_width, math.max(PAGE_MENU_WIDTH, widest + 2 * PAGE_MENU_PADDING_H)))
	end

	-- Every row is PAGE_MENU_ITEM_HEIGHT tall, its separator included, so that
	-- a tap finds its row by its height alone.
	function CardDropdown:makeRow(item, width, focused)
		if not item then
			return VerticalSpan:new({ width = PAGE_MENU_ITEM_HEIGHT })
		end
		local line_height = item.separator and Size.line.thin or 0
		local label = TextWidget:new({
			text = getDropdownItemText(item),
			face = HEADER_MENU_FACE,
			bold = item.active and true or false,
			fgcolor = item.enabled == false and Blitbuffer.COLOR_GRAY or Blitbuffer.COLOR_BLACK,
			max_width = math.max(1, width - 2 * PAGE_MENU_PADDING_H),
		})
		local row = FrameContainer:new({
			background = focused and Blitbuffer.COLOR_LIGHT_GRAY or Blitbuffer.COLOR_WHITE,
			bordersize = 0,
			margin = 0,
			padding = 0,
			LeftContainer:new({
				allow_mirroring = false,
				dimen = Geom:new({ w = width, h = PAGE_MENU_ITEM_HEIGHT - line_height }),
				HorizontalGroup:new({
					HorizontalSpan:new({ width = PAGE_MENU_PADDING_H }),
					label,
				}),
			}),
		})
		if line_height == 0 then
			return row
		end
		return VerticalGroup:new({
			row,
			LineWidget:new({
				background = Blitbuffer.COLOR_LIGHT_GRAY,
				dimen = Geom:new({ w = width, h = line_height }),
			}),
		})
	end

	-- The card footer's chevrons, an arrow greyed out where there is no page to
	-- go to.
	function CardDropdown:makePagerArrow(icon, enabled)
		local plugin = self.parent_popup and self.parent_popup.plugin
		local icon_file = plugin and plugin.getPluginIconFile and plugin:getPluginIconFile(icon)
		return IconWidget:new({
			file = icon_file,
			icon = not icon_file and icon or nil,
			width = DICTIONARY_ICON_SIZE,
			height = DICTIONARY_ICON_SIZE,
			alpha = true,
			is_icon = icon_file and true or nil,
			dim = not enabled,
		})
	end

	-- ‹ n/m ›, with the card footer's chevrons.
	function CardDropdown:makePager(width)
		local third = math.floor(width / 3)
		local line_height = Size.line.thin
		local height = PAGE_MENU_ITEM_HEIGHT - line_height

		local function cell(widget, cell_width)
			return CenterContainer:new({ dimen = Geom:new({ w = cell_width, h = height }), widget })
		end

		return VerticalGroup:new({
			LineWidget:new({
				background = Blitbuffer.COLOR_LIGHT_GRAY,
				dimen = Geom:new({ w = width, h = line_height }),
			}),
			HorizontalGroup:new({
				cell(self:makePagerArrow(ICON_PREVIOUS, self.page > 1), third),
				cell(
					TextWidget:new({
						text = string.format("%d / %d", self.page, self.page_count),
						face = HEADER_MENU_FACE,
					}),
					width - 2 * third
				),
				cell(self:makePagerArrow(ICON_NEXT, self.page < self.page_count), third),
			}),
		})
	end

	function CardDropdown:makeContainer()
		local rows = {}
		local focus = self.show_focus and self.focus or nil
		for position = 1, #self.pinned_items do
			rows[#rows + 1] = self:makeRow(self.pinned_items[position], self.content_width, focus == position)
		end
		local first = (self.page - 1) * self.rows_per_page
		for position = 1, self.rows_per_page do
			-- The last page is padded, so the list keeps its size from page to page.
			local row = #self.pinned_items + position
			rows[#rows + 1] = self:makeRow(self.paged_items[first + position], self.content_width, focus == row)
		end
		if self.page_count > 1 then
			rows[#rows + 1] = self:makePager(self.content_width)
		end
		return FrameContainer:new({
			background = Blitbuffer.COLOR_WHITE,
			bordersize = self.border_size,
			color = Blitbuffer.COLOR_DARK_GRAY,
			margin = 0,
			padding = 0,
			VerticalGroup:new(rows),
		})
	end

	-- How many items, besides the pinned ones, fit in `limit` pixels, and in
	-- how many pages.
	function CardDropdown:paginate(limit)
		local count = math.max(1, #self.paged_items)
		local frame = 2 * self.border_size + #self.pinned_items * PAGE_MENU_ITEM_HEIGHT
		if count * PAGE_MENU_ITEM_HEIGHT + frame <= limit then
			return count, 1
		end
		-- One row goes to the pager.
		local rows = math.max(1, math.floor((limit - frame) / PAGE_MENU_ITEM_HEIGHT) - 1)
		return rows, math.ceil(count / rows)
	end

	-- Where the list goes, and how many items it shows at a time.
	function CardDropdown:layout(screen_width, screen_height, card)
		local frame = 2 * self.border_size
		local width = self.content_width + frame
		local anchor = self.anchor_dimen
		local max_height = math.floor(screen_height * DROPDOWN_MAX_HEIGHT_RATIO)

		local x
		if anchor then
			x = anchor.align_left and anchor.x or (anchor.x + anchor.w - width)
		elseif card then
			x = card.x + math.floor((card.w - width) / 2)
		else
			x = math.floor((screen_width - width) / 2)
		end
		if card then
			x = clamp(x, card.x + DROPDOWN_CARD_INSET, card.x + card.w - DROPDOWN_CARD_INSET - width)
		end
		x = clamp(x, CARD_EDGE_MARGIN, screen_width - width - CARD_EDGE_MARGIN)

		if not anchor then
			local rows, pages = self:paginate(math.min(max_height, screen_height - 2 * CARD_EDGE_MARGIN))
			local height = (#self.pinned_items + rows + (pages > 1 and 1 or 0)) * PAGE_MENU_ITEM_HEIGHT + frame
			local y = card and (card.y + CARD_BORDER_SIZE + CARD_PADDING_TOP) or math.floor((screen_height - height) / 2)
			return x, clamp(y, CARD_EDGE_MARGIN, screen_height - height - CARD_EDGE_MARGIN), width, height, rows, pages
		end

		local below_y = anchor.y + anchor.h + DROPDOWN_GAP
		local space_below = screen_height - CARD_EDGE_MARGIN - below_y
		local space_above = anchor.y - DROPDOWN_GAP - CARD_EDGE_MARGIN
		local rows, pages = self:paginate(math.min(max_height, math.max(space_below, space_above)))
		local height = (#self.pinned_items + rows + (pages > 1 and 1 or 0)) * PAGE_MENU_ITEM_HEIGHT + frame

		local y
		if card and below_y + height <= card.y + card.h - CARD_BORDER_SIZE then
			y = below_y -- inside the card
		elseif height <= space_below then
			y = below_y -- across the card's bottom edge
		elseif height <= space_above then
			y = anchor.y - DROPDOWN_GAP - height -- above the button
		else
			y = space_below >= space_above and below_y or (anchor.y - DROPDOWN_GAP - height)
		end
		y = clamp(y, CARD_EDGE_MARGIN, math.max(CARD_EDGE_MARGIN, screen_height - height - CARD_EDGE_MARGIN))

		return x, y, width, height, rows, pages
	end

	function CardDropdown:getActivePosition()
		for index = 1, #self.paged_items do
			if self.paged_items[index].active then
				return index
			end
		end
		return 1
	end

	function CardDropdown:buildLayout()
		self.container = self:makeContainer()
		self[1] = TopContainer:new({
			dimen = Screen:getSize(),
			VerticalGroup:new({
				VerticalSpan:new({ width = self.visible_dimen.y }),
				HorizontalGroup:new({
					HorizontalSpan:new({ width = self.visible_dimen.x }),
					self.container,
				}),
			}),
		})
	end

	function CardDropdown:init()
		self.items = self.items or {}
		self.border_size = Size.border.thin
		self.pinned_items = {}
		self.paged_items = {}
		for index = 1, #self.items do
			local item = self.items[index]
			-- Only the items at the start of the list can be pinned.
			if item.pinned and #self.paged_items == 0 then
				self.pinned_items[#self.pinned_items + 1] = item
			else
				self.paged_items[#self.paged_items + 1] = item
			end
		end

		local screen_width = Screen:getWidth()
		local screen_height = Screen:getHeight()
		local card = self:getCardBounds()
		self.content_width = self:getContentWidth(card, self.border_size)

		local x, y, width, height, rows, pages = self:layout(screen_width, screen_height, card)
		self.rows_per_page = rows
		self.page_count = pages
		-- Opens on the page of the item shown, which keys start from.
		local active = self:getActivePosition()
		self.page = math.floor((active - 1) / rows) + 1
		if self.show_focus == nil then
			self.show_focus = not IS_TOUCH_DEVICE
		end
		self:setFocus(#self.pinned_items + active - (self.page - 1) * rows, 1)

		self.visible_dimen = Geom:new({ x = x, y = y, w = width, h = height })
		self.dimen = Screen:getSize()
		self:buildLayout()

		if IS_TOUCH_DEVICE then
			self.ges_events = tapEvent("TapPageMenu", self.dimen)
		end

		if HAS_KEYS then
			local group = Device.input.group
			self.key_events = {
				Close = { { group.Back } },
				NextPage = { { group.PgFwd } },
				PrevPage = { { group.PgBack } },
			}
			if Device:hasDPad() then
				self.key_events.FocusUp = { { "Up" } }
				self.key_events.FocusDown = { { "Down" } }
				self.key_events.NextPageRight = { { "Right" }, event = "NextPage" }
				self.key_events.PrevPageLeft = { { "Left" }, event = "PrevPage" }
				self.key_events.Press = { { "Press" } }
			end
		end
	end

	-- The rows of the page shown: the pinned items, then the page's.
	function CardDropdown:getRowCount()
		local first = (self.page - 1) * self.rows_per_page
		return #self.pinned_items + math.max(0, math.min(self.rows_per_page, #self.paged_items - first))
	end

	function CardDropdown:getRowItem(row)
		local pinned = #self.pinned_items
		if row <= pinned then
			return self.pinned_items[row]
		end
		return self.paged_items[(self.page - 1) * self.rows_per_page + row - pinned]
	end

	-- Selects `row`, or the nearest item that can be chosen from it in
	-- `direction` (1 down, -1 up). Returns false when there is none.
	function CardDropdown:setFocus(row, direction)
		local count = self:getRowCount()
		row = clamp(row, 1, math.max(1, count))
		while row >= 1 and row <= count do
			local item = self:getRowItem(row)
			if item and item.enabled ~= false then
				self.focus = row
				return true
			end
			row = row + direction
		end
		return false
	end

	function CardDropdown:refresh()
		self:buildLayout()
		UIManager:setDirty(self, function()
			return "ui", self.visible_dimen
		end)
		return true
	end

	-- Up and Down move the selection; at the edge of a page they go on to the
	-- next or previous one. The first key only shows where the selection is.
	function CardDropdown:moveFocus(direction)
		if not self.show_focus then
			self.show_focus = true
			return self:refresh()
		end
		local focus = self.focus or 0
		if self:setFocus(focus + direction, direction) and self.focus ~= focus then
			return self:refresh()
		end
		if direction > 0 and self.page < self.page_count then
			self.page = self.page + 1
			self:setFocus(#self.pinned_items + 1, 1)
		elseif direction < 0 and self.page > 1 then
			self.page = self.page - 1
			self:setFocus(self:getRowCount(), -1)
		else
			self.focus = focus
		end
		return self:refresh()
	end

	function CardDropdown:onFocusUp()
		return self:moveFocus(-1)
	end

	function CardDropdown:onFocusDown()
		return self:moveFocus(1)
	end

	function CardDropdown:onNextPage()
		return self:goToPage(self.page + 1)
	end

	function CardDropdown:onPrevPage()
		return self:goToPage(self.page - 1)
	end

	function CardDropdown:onPress()
		if not self.show_focus then
			self.show_focus = true
			return self:refresh()
		end
		return self:chooseItem(self.focus and self:getRowItem(self.focus))
	end

	function CardDropdown:onShow()
		UIManager:setDirty(self.parent_popup and self.parent_popup.dialog or self, function()
			return "ui", self.visible_dimen or Screen:getSize()
		end)
	end

	function CardDropdown:onCloseWidget()
		UIManager:setDirty(self.parent_popup and self.parent_popup.dialog or self, function()
			return "partial", self.visible_dimen or Screen:getSize()
		end)
	end

	-- Closed by itself (a tap outside, an item, Back), or replaced by
	-- `replacement` (a submenu, or the list it goes back to).
	function CardDropdown:dismiss(replacement)
		UIManager:close(self)
		if self.close_callback then
			self.close_callback(self, replacement)
		end
	end

	function CardDropdown:replaceWith(items, previous)
		local replacement = CardDropdown:new({
			parent_popup = self.parent_popup,
			items = items,
			anchor_dimen = self.anchor_dimen,
			close_callback = self.close_callback,
			previous = previous,
			show_focus = self.show_focus,
		})
		self:dismiss(replacement)
		UIManager:show(replacement)
		return true
	end

	function CardDropdown:openSubmenu(item)
		local items = { { text = item.text, back = true, separator = true, pinned = true } }
		for index = 1, #item.sub_items do
			items[#items + 1] = item.sub_items[index]
		end
		return self:replaceWith(items, self)
	end

	function CardDropdown:goBack()
		local previous = self.previous
		return self:replaceWith(previous.items, previous.previous)
	end

	function CardDropdown:onClose()
		self:dismiss()
		return true
	end

	function CardDropdown:goToPage(page)
		page = clamp(page, 1, self.page_count)
		if page == self.page then
			return true
		end
		self.page = page
		self:setFocus(#self.pinned_items + 1, 1)
		return self:refresh()
	end

	-- The item at screen height `y` (nil on the padding of the last page), or
	-- "pager" on the pager's row.
	function CardDropdown:getItemAt(y)
		local pinned = #self.pinned_items
		local row = math.floor((y - self.visible_dimen.y - self.border_size) / PAGE_MENU_ITEM_HEIGHT) + 1
		row = clamp(row, 1, pinned + self.rows_per_page + (self.page_count > 1 and 1 or 0))
		if row <= pinned then
			return self.pinned_items[row]
		end
		row = row - pinned
		if row > self.rows_per_page then
			return "pager"
		end
		return self.paged_items[(self.page - 1) * self.rows_per_page + row]
	end

	function CardDropdown:onTapPageMenu(_arg, ges)
		if not ges or not ges.pos or not self.visible_dimen then
			return false
		end

		if ges.pos:notIntersectWith(self.visible_dimen) then
			self:dismiss()
			return true
		end

		local item = self:getItemAt(ges.pos.y)
		if item == "pager" then
			local third = math.floor(self.visible_dimen.w / 3)
			local offset = ges.pos.x - self.visible_dimen.x
			if offset < third then
				return self:goToPage(self.page - 1)
			elseif offset >= self.visible_dimen.w - third then
				return self:goToPage(self.page + 1)
			end
			return true
		end
		return self:chooseItem(item)
	end

	function CardDropdown:chooseItem(item)
		if not item or item.enabled == false then
			return true
		end
		if item.back and self.previous then
			return self:goBack()
		end
		if item.sub_items then
			return self:openSubmenu(item)
		end

		self:dismiss()
		if item.callback then
			return item.callback()
		end
		return true
	end

	-- The list of cards, below the card's title.
	SimplePageMenu = CardDropdown:extend({
		active_index = PAGE_DICTIONARY,
	})

	function SimplePageMenu:init()
		local parent = self.parent_popup
		local plugin = parent and parent.plugin
		self.cards = plugin and plugin:getVisibleCards() or CARD_IDS

		self.items = {}
		for position = 1, #self.cards do
			local page_index = self.cards[position]
			self.items[position] = {
				text = PAGE_TITLES[page_index],
				active = page_index == self.active_index,
				callback = function()
					return plugin and plugin:switchToPage(page_index) or true
				end,
			}
		end
		self.close_callback = function(menu)
			if parent and parent.page_menu == menu then
				parent.page_menu = nil
			end
		end

		CardDropdown.init(self)
	end

	CarouselRow = InputContainer:extend({
		popup = nil,
		active_index = PAGE_DICTIONARY,
		screen_width = nil,
		card_width = nil,
		card_height = nil,
		cards = nil,
		active_card = nil,
		active_container = nil,
		positions = nil,
		card_shadow = nil,
		side_tab_widgets = nil,
		side_tab_bounds = nil,
		side_tab_position = nil,
		card_y = 0,
	})

	function CarouselRow:init()
		self.screen_width = self.screen_width or Screen:getWidth()
		self.card_width = self.card_width or math.floor(self.screen_width * CARD_WIDTH_RATIO)
		self.card_height = self.card_height or math.floor(Screen:getHeight() * CARD_HEIGHT_RATIO)
		self.active_index = self.active_index or PAGE_DICTIONARY
		self.cards = {}
		self:updateCardShadow()
		self.side_tab_widgets = {}
		self.side_tab_bounds = {}

		self.side_tab_position = nil
		self:updateCardOrder()
		self.tab_protrusion = self:useTabsMode() and math.max(0, TAB_TOUCH_HEIGHT - SIDE_TAB_BORDER_SIZE) or 0
		self.card_y = self.tab_protrusion
		self.dimen = Geom:new({
			x = 0,
			y = 0,
			w = self.screen_width,
			h = self.card_height + self.tab_protrusion,
		})

		self:buildCardPositions()
		self:buildVisibleCards()
		if self:useTabsMode() then
			self:buildSideTabs()
		end

		self:buildActiveContainer()
	end

	-- The cards shown, in their order, and the active card's neighbours (nil at
	-- either end).
	function CarouselRow:updateCardOrder()
		local plugin = self.popup and self.popup.plugin
		self.card_order = plugin and plugin:getVisibleCards() or CARD_IDS
		self.prev_index = plugin and plugin:getNeighborCard(self.active_index, -1, self.card_order)
		self.next_index = plugin and plugin:getNeighborCard(self.active_index, 1, self.card_order)
	end

	function CarouselRow:useTabsMode()
		return self.popup
			and self.popup.plugin
			and type(self.popup.plugin.useTabsMode) == "function"
			and self.popup.plugin:useTabsMode()
	end

	function CarouselRow:useCardShadows()
		return popupShowsCardShadows(self.popup)
	end

	function CarouselRow:updateCardShadow()
		local enabled = self:useCardShadows() and CARD_SHADOW_EXTENT > 0
		local radius = math.max(0, getPopupCardRadius(self.popup) or 0)
		if enabled and not self.card_shadow then
			self.card_shadow = CardShadow:new({
				width = self.card_width,
				height = self.card_height,
				radius = radius,
			})
		elseif enabled and self.card_shadow.radius ~= radius then
			self.card_shadow.radius = radius
			self.card_shadow:_freeBuffers()
		elseif not enabled and self.card_shadow then
			self.card_shadow:free()
			self.card_shadow = nil
		end
	end

	function CarouselRow:buildActiveContainer()
		if not self.active_card then
			return
		end

		self.active_container = TopContainer:new({
			dimen = self.dimen,
			VerticalGroup:new({
				VerticalSpan:new({ width = self.card_y or 0 }),
				CenterContainer:new({
					dimen = Geom:new({ w = self.screen_width, h = self.card_height }),
					self.active_card,
				}),
			}),
		})
		self[1] = self.active_container
	end

	function CarouselRow:buildVisibleCards()
		if not self.popup then
			return
		end

		local use_tabs = self:useTabsMode()
		for position = 1, #self.card_order do
			local index = self.card_order[position]
			local is_neighbor = index == self.prev_index or index == self.next_index
			if index == self.active_index or (not use_tabs and is_neighbor) then
				local card = self:makeCard(index, index == self.active_index)
				if index == self.active_index then
					self.active_card = card
				end
			end
		end
	end

	function CarouselRow:buildCardPositions()
		local active_x = math.floor((self.screen_width - self.card_width) / 2)
		self.positions = { [self.active_index] = active_x }
		if self.prev_index then
			self.positions[self.prev_index] = active_x - self.card_width - CARD_GAP
		end
		if self.next_index then
			self.positions[self.next_index] = active_x + self.card_width + CARD_GAP
		end
	end

	function CarouselRow:buildSideTabs()
		self.side_tab_widgets = {}
		self.side_tab_bounds = {}

		local active_x = self.positions and self.positions[self.active_index]
		if not active_x then
			return
		end

		local height = TAB_TOUCH_HEIGHT
		local y = 0
		local card_radius = getPopupCardRadius(self.popup)
		local tab_radius = getRoundedTabRadius(card_radius)
		local available_width = math.max(1, self.card_width or 1)
		local x = active_x
		local specs = {}
		local used_width = 0

		for position = 1, #self.card_order do
			local page_index = self.card_order[position]
			local active = page_index == self.active_index
			local text = getTabLabel(page_index)
			local width = getCompactTabWidth(text, active)
			specs[#specs + 1] = {
				page_index = page_index,
				text = text,
				width = width,
				active = active,
			}
			used_width = used_width + width
		end

		if used_width > available_width then
			local base_width = math.max(1, math.floor(available_width / #specs))
			used_width = 0
			for index, spec in ipairs(specs) do
				spec.width = index == #specs and math.max(1, available_width - base_width * (#specs - 1)) or base_width
				used_width = used_width + spec.width
			end
		end

		local first_card = self.card_order[1]
		for _, spec in ipairs(specs) do
			local extend_dictionary_border = card_radius
				and card_radius > 0
				and self.active_index ~= first_card
				and spec.page_index == first_card
			local tab_border_size = math.max(1, SIDE_TAB_BORDER_SIZE or 1)
			self.side_tab_widgets[spec.page_index] = CardTabButton:new({
				text = spec.text,
				width = spec.width,
				height = height,
				active = spec.active,
				radius = tab_radius,
				bottom_left_inset = extend_dictionary_border and card_radius or 0,
				left_extension_height = extend_dictionary_border
						and math.max(0, card_radius - tab_border_size - TAB_CARD_JOIN_GAP)
					or 0,
				show_parent = self.popup,
				callback = function()
					return self.popup.plugin:switchToPage(spec.page_index)
				end,
			})

			self.side_tab_bounds[spec.page_index] = Geom:new({
				x = x,
				y = y,
				w = spec.width,
				h = height,
			})
			x = x + spec.width
		end
	end

	function CarouselRow:paintSideTabs(bb, base_x, base_y)
		if not self:useTabsMode() then
			return
		end

		for position = 1, #self.card_order do
			local page_index = self.card_order[position]
			local widget = self.side_tab_widgets and self.side_tab_widgets[page_index]
			local bounds = self.side_tab_bounds and self.side_tab_bounds[page_index]
			if widget and bounds then
				local x = (base_x or 0) + bounds.x
				local y = (base_y or 0) + bounds.y
				if widget.dimen then
					widget.dimen.x = x
					widget.dimen.y = y
					widget.dimen.w = bounds.w
					widget.dimen.h = bounds.h
				end
				widget:paintTo(bb, x, y)
			end
		end
	end

	function CarouselRow:paintActiveTabConnector(bb, base_x, base_y)
		if not self:useTabsMode() then
			return
		end

		local bounds = self.side_tab_bounds and self.side_tab_bounds[self.active_index]
		if not bounds then
			return
		end

		local active_tab = self.side_tab_widgets and self.side_tab_widgets[self.active_index]
		local active_tab_border_size = active_tab and active_tab.border_size or SIDE_TAB_BORDER_SIZE or 1
		local border_size = math.max(1, CARD_BORDER_SIZE or 1, active_tab_border_size)
		local card_radius = getPopupCardRadius(self.popup)
		local active_x = self.positions and self.positions[self.active_index]
		local card_x = (base_x or 0) + (active_x or bounds.x)
		local card_y = (base_y or 0) + (self.card_y or 0)
		local card_right = card_x + self.card_width

		local tab_left = (base_x or 0) + bounds.x
		local tab_right = tab_left + bounds.w
		local cover_x = math.max(card_x + border_size, tab_left + active_tab_border_size)
		local cover_right = math.min(card_right - border_size, tab_right - active_tab_border_size)
		local cover_width = math.max(1, cover_right - cover_x)

		self.active_tab_connector = self.active_tab_connector
			or LineWidget:new({
				background = Blitbuffer.COLOR_WHITE,
				dimen = Geom:new({ w = cover_width, h = border_size }),
			})
		self.active_tab_connector.dimen = Geom:new({
			x = cover_x,
			y = card_y,
			w = cover_width,
			h = border_size,
		})
		self.active_tab_connector:paintTo(bb, cover_x, card_y)

		if not card_radius or card_radius <= 0 then
			return
		end

		if self.active_index == self.card_order[1] then
			local bridge_height = math.max(border_size, math.min(card_radius, Screen:scaleBySize(5)))
			local bridge_x = cover_x
			local bridge_right = math.min(tab_right - active_tab_border_size, card_right - border_size)
			local bridge_width = math.max(1, bridge_right - bridge_x)

			self.active_tab_first_bridge = self.active_tab_first_bridge
				or LineWidget:new({
					background = Blitbuffer.COLOR_WHITE,
					dimen = Geom:new({ w = bridge_width, h = bridge_height }),
				})
			self.active_tab_first_bridge.dimen = Geom:new({
				x = bridge_x,
				y = card_y,
				w = bridge_width,
				h = bridge_height,
			})
			self.active_tab_first_bridge:paintTo(bb, bridge_x, card_y)
			return
		end

		local first_tab_bounds = self.side_tab_bounds and self.side_tab_bounds[self.card_order[1]]
		local first_tab_left = first_tab_bounds and ((base_x or 0) + first_tab_bounds.x) or card_x
		local left_join_x = math.max(first_tab_left, card_x + card_radius)
		local left_join_w = math.max(0, cover_x - left_join_x)
		if left_join_w > 0 then
			self.rounded_left_join_line = self.rounded_left_join_line
				or LineWidget:new({
					background = Blitbuffer.COLOR_BLACK,
					dimen = Geom:new({ w = left_join_w, h = border_size }),
				})
			self.rounded_left_join_line.dimen = Geom:new({
				x = left_join_x,
				y = card_y,
				w = left_join_w,
				h = border_size,
			})
			self.rounded_left_join_line:paintTo(bb, left_join_x, card_y)
		end
	end

	function CarouselRow:getSideTabPage(pos, row_y)
		if not self:useTabsMode() or type(pos) ~= "table" then
			return nil
		end

		for position = 1, #self.card_order do
			local page_index = self.card_order[position]
			local bounds = self.side_tab_bounds and self.side_tab_bounds[page_index]
			if bounds then
				local absolute_bounds = Geom:new({
					x = bounds.x,
					y = (row_y or 0) + bounds.y,
					w = bounds.w,
					h = bounds.h,
				})

				if type(pos.notIntersectWith) == "function" then
					if not pos:notIntersectWith(absolute_bounds) then
						return page_index
					end
				elseif pos.x and pos.y then
					if
						pos.x >= absolute_bounds.x
						and pos.x <= absolute_bounds.x + absolute_bounds.w
						and pos.y >= absolute_bounds.y
						and pos.y <= absolute_bounds.y + absolute_bounds.h
					then
						return page_index
					end
				end
			end
		end

		return nil
	end

	function CarouselRow:getSize()
		return self.dimen
	end

	function CarouselRow:getActiveCardDimen(row_y)
		local card_x = self.positions and self.positions[self.active_index]
		if not card_x then
			card_x = math.floor(((self.screen_width or Screen:getWidth()) - (self.card_width or 0)) / 2)
		end

		local shadow_extent = self:useCardShadows() and CARD_SHADOW_EXTENT or 0
		return Geom:new({
			x = card_x,
			y = (row_y or 0) + (self.card_y or 0),
			w = (self.card_width or 1) + shadow_extent,
			h = (self.card_height or 1) + shadow_extent,
		})
	end

	function CarouselRow:getActiveCardContentDimen(row_y)
		local card_x = self.positions and self.positions[self.active_index]
		if not card_x then
			card_x = math.floor(((self.screen_width or Screen:getWidth()) - (self.card_width or 0)) / 2)
		end

		local card_y = (row_y or 0) + (self.card_y or 0)
		local top_offset = CARD_BORDER_SIZE + CARD_PADDING_TOP
		local bottom_offset = CARD_BORDER_SIZE + CARD_PADDING_BOTTOM
		return Geom:new({
			x = card_x + CARD_BORDER_SIZE,
			y = card_y + top_offset,
			w = math.max(1, (self.card_width or 1) - 2 * CARD_BORDER_SIZE),
			h = math.max(1, (self.card_height or 1) - top_offset - bottom_offset),
		})
	end

	function CarouselRow:paintCardShadow(bb, base_x, base_y, index)
		if not self:useCardShadows() or CARD_SHADOW_EXTENT <= 0 then
			return
		end

		local card_x = self.positions and self.positions[index]
		if not self.card_shadow or not card_x then
			return
		end

		local x = (base_x or 0) + card_x
		local y = (base_y or 0) + (self.card_y or 0)
		self.card_shadow:paintTo(bb, x, y)
	end

	function CarouselRow:paintCard(bb, base_x, base_y, index)
		local card = index and self.cards and self.cards[index]
		local card_x = index and self.positions and self.positions[index]
		if not card or not card_x then
			return
		end

		local x = (base_x or 0) + card_x
		local y = (base_y or 0) + (self.card_y or 0)
		self:paintCardShadow(bb, base_x, base_y, index)

		if card.dimen then
			card.dimen.x = x
			card.dimen.y = y
			card.dimen.w = self.card_width
			card.dimen.h = self.card_height
		end
		card:paintTo(bb, x, y)
	end

	function CarouselRow:paintTo(bb, x, y)
		x = x or (self.dimen and self.dimen.x) or 0
		y = y or (self.dimen and self.dimen.y) or 0

		if not self:useTabsMode() then
			self:paintCard(bb, x, y, self.prev_index)
			self:paintCard(bb, x, y, self.next_index)
		end

		if self.active_container then
			self:paintCardShadow(bb, x, y, self.active_index)
			self.active_container:paintTo(bb, x, y)
		else
			self:paintCard(bb, x, y, self.active_index)
		end

		if self:useTabsMode() then
			self:paintSideTabs(bb, x, y)
			self:paintActiveTabConnector(bb, x, y)
		end
	end

	function CarouselRow:makeCard(index, is_active)
		local popup = self.popup
		if not popup then
			return nil
		end

		local payload = popup.plugin:getPagePayload(popup.state, index, is_active)
		local scroll_key = popup.plugin:getCardScrollKey(popup.state, index)
		local card = popup:makeCard(payload, self.card_width, self.card_height, scroll_key, is_active)
		self.cards[index] = card

		return card
	end

	function CarouselRow:replaceActiveCard()
		local card = self:makeCard(self.active_index, true)
		if not card then
			return false
		end

		self.active_card = card
		self:buildActiveContainer()
		return true
	end

	function CarouselRow:rebuildForPage(index)
		self.active_index = index or PAGE_DICTIONARY
		self:updateCardOrder()
		self.cards = {}
		self.side_tab_widgets = {}
		self.side_tab_bounds = {}
		self.active_card = nil
		self.active_container = nil
		self:updateCardShadow()

		self.tab_protrusion = self:useTabsMode() and math.max(0, TAB_TOUCH_HEIGHT - SIDE_TAB_BORDER_SIZE) or 0
		self.card_y = self.tab_protrusion
		if self.dimen then
			self.dimen.h = self.card_height + self.tab_protrusion
		end

		self:buildCardPositions()
		self:buildVisibleCards()
		if self:useTabsMode() then
			self:buildSideTabs()
		end

		self:buildActiveContainer()
		return true
	end

	function CarouselRow:free(...)
		if self.card_shadow then
			self.card_shadow:free()
			self.card_shadow = nil
		end
		WidgetContainer.free(self, ...)
	end

	LookupPreviewPopup = InputContainer:extend({
		plugin = nil,
		state = nil,
		active_index = PAGE_DICTIONARY,
		selection_bounds = nil,
		dialog = nil,
		anchor_top = false,
		card_container = nil,
		visible_dimen = nil,
		page_menu = nil,
	})

	function LookupPreviewPopup:shouldAnchorTop(row_height)
		local bounds = self.selection_bounds
		if type(bounds) ~= "table" or not bounds.top or not bounds.bottom then
			return false
		end

		local screen_height = Screen:getHeight()
		local top_card_bottom = CARD_EDGE_MARGIN + row_height
		local bottom_card_top = screen_height - CARD_EDGE_MARGIN - row_height

		if bottom_card_top > bounds.bottom + FLOATING_SELECTION_GAP then
			return false
		end
		if top_card_bottom < bounds.top - FLOATING_SELECTION_GAP then
			return true
		end

		local space_above = math.max(0, bounds.top - CARD_EDGE_MARGIN - FLOATING_SELECTION_GAP)
		local space_below = math.max(0, screen_height - bounds.bottom - CARD_EDGE_MARGIN - FLOATING_SELECTION_GAP)
		return space_above > space_below
	end

	function LookupPreviewPopup:makeHeaderText(text, face, bold, callback, width, hint)
		local widget
		if callback then
			widget = HeaderSubtitleButton:new({
				text = text or EMPTY_TEXT,
				face = face,
				bold = bold,
				width = width,
				show_parent = self,
				callback = callback,
				hint = hint,
			})
		else
			widget = makeTextLabel(text or EMPTY_TEXT, face, width, bold)
		end

		local size = getWidgetSize(widget)
		return LeftContainer:new({
			allow_mirroring = false,
			dimen = Geom:new({ w = width, h = math.max(1, size.h or Screen:scaleBySize(14)) }),
			widget,
		})
	end

	-- The active card's header has a back button when the lookup was made
	-- inside the preview, a button to edit the looked up text and one to
	-- expand the cards or make them compact again (as a spread or pinch does).
	function LookupPreviewPopup:makeHeaderNavigation(is_active)
		if not (is_active and self.plugin and self.state) then
			return nil, nil, nil
		end

		local back_button
		local parent = self.state.parent
		if parent then
			back_button = HeaderPageMenuButton:new({
				icon = ICON_PREVIOUS,
				icon_file = self.plugin:getPluginIconFile(ICON_PREVIOUS),
				width = HEADER_MENU_WIDTH,
				show_parent = self,
				hint = string.format(_("Back to %s"), parent.search_text or ""),
				callback = function()
					return self.plugin:goBack()
				end,
			})
		end

		local edit_button = HeaderPageMenuButton:new({
			icon = ICON_EDIT_FALLBACK,
			icon_file = self.plugin:getPluginIconFile(ICON_EDIT),
			width = HEADER_MENU_WIDTH,
			show_parent = self,
			hint = _("Edit the looked up text"),
			callback = function()
				return self.plugin:showEditDialog()
			end,
		})

		local expanded = self.plugin:isCardExpanded(self.state)
		local height_icon = expanded and ICON_COMPACT or ICON_EXPAND
		local height_button = HeaderPageMenuButton:new({
			icon = expanded and ICON_COMPACT_FALLBACK or ICON_EXPAND_FALLBACK,
			icon_file = self.plugin:getPluginIconFile(height_icon),
			width = HEADER_MENU_WIDTH,
			show_parent = self,
			hint = expanded and _("Make the card compact") or _("Expand the card"),
			callback = function()
				return self.plugin:setCardExpanded(not expanded)
			end,
		})
		return back_button, edit_button, height_button
	end

	function LookupPreviewPopup:makeHeader(payload, content_width, is_active)
		payload = payload or {}

		local back_button, edit_button, height_button = self:makeHeaderNavigation(is_active)

		local text_width = content_width
		for _, button in ipairs({ back_button or false, edit_button or false, height_button or false }) do
			if button then
				text_width = text_width - HEADER_MENU_WIDTH - HEADER_TITLE_MENU_GAP
			end
		end
		text_width = math.max(1, text_width)

		-- The title is the card's name; on the active card, with ▾, it opens the
		-- list of cards. Tabs already name and switch the cards, so with tabs
		-- the subtitle takes the title's place.
		local hide_redundant_title = self:useTabsMode()
		local text_items = {}
		if not hide_redundant_title then
			local title = PAGE_TITLES[payload.page_type] or payload.title or EMPTY_TEXT
			local can_switch = is_active and self.plugin and #self.plugin:getVisibleCards() > 1
			text_items[#text_items + 1] = self:makeHeaderText(
				can_switch and (title .. " ▾") or title,
				TITLE_FACE,
				true,
				can_switch and function()
					return self:showPageMenu()
				end or nil,
				text_width,
				_("Choose which card to show")
			)
		end

		if payload.subtitle and payload.subtitle ~= "" then
			if #text_items > 0 then
				text_items[#text_items + 1] = VerticalSpan:new({ width = HEADER_GAP })
			end
			local subtitle_face = hide_redundant_title and TITLE_FACE or SUBTITLE_FACE
			text_items[#text_items + 1] = self:makeHeaderText(
				payload.subtitle,
				subtitle_face,
				hide_redundant_title,
				payload.subtitle_callback,
				text_width,
				payload.subtitle_hint or SUBTITLE_HINTS[payload.page_type]
			)
		end

		local text_block = VerticalGroup:new(text_items)
		local row_height = getWidgetSize(text_block).h or Screen:scaleBySize(24)
		if back_button or edit_button or height_button then
			row_height = math.max(row_height, HEADER_MENU_HEIGHT)
		end

		local function headerButton(button)
			return CenterContainer:new({
				dimen = Geom:new({ w = HEADER_MENU_WIDTH, h = row_height }),
				button,
			})
		end

		local row_items = {}
		if back_button then
			row_items[#row_items + 1] = headerButton(back_button)
			row_items[#row_items + 1] = HorizontalSpan:new({ width = HEADER_TITLE_MENU_GAP })
		end
		row_items[#row_items + 1] = LeftContainer:new({
			allow_mirroring = false,
			dimen = Geom:new({ w = text_width, h = row_height }),
			text_block,
		})
		for _, button in ipairs({ edit_button or false, height_button or false }) do
			if button then
				row_items[#row_items + 1] = HorizontalSpan:new({ width = HEADER_TITLE_MENU_GAP })
				row_items[#row_items + 1] = headerButton(button)
			end
		end

		return VerticalGroup:new({
			HorizontalGroup:new(row_items),
			VerticalSpan:new({ width = HEADER_SEPARATOR_GAP }),
			LineWidget:new({
				background = Blitbuffer.COLOR_GRAY,
				dimen = Geom:new({ w = content_width, h = math.max(1, Screen:scaleBySize(1)) }),
			}),
			VerticalSpan:new({ width = HEADER_SEPARATOR_GAP }),
		})
	end

	function LookupPreviewPopup:getButtonWidths(button_specs, content_width)
		local separator_count = 0
		for index = 2, #button_specs do
			if button_specs[index].separator_before ~= false then
				separator_count = separator_count + 1
			end
		end
		local safe_content_width = math.max(1, content_width - BUTTON_ROW_SAFETY_WIDTH)
		local available_width = math.max(1, safe_content_width - DICTIONARY_BUTTON_SEPARATOR_WIDTH * separator_count)
		local weights = {}
		local total_weight = 0

		for index, item in ipairs(button_specs) do
			local weight = tonumber(item.weight) or 1
			if weight <= 0 then
				weight = 1
			end
			weights[index] = weight
			total_weight = total_weight + weight
		end

		local widths = {}
		local used_width = 0
		for index = 1, #button_specs do
			if index == #button_specs then
				widths[index] = math.max(1, available_width - used_width)
			else
				widths[index] = math.max(1, math.floor(available_width * weights[index] / total_weight))
				used_width = used_width + widths[index]
			end
		end

		return widths
	end

	function LookupPreviewPopup:makeDictionaryButtons(payload, content_width)
		local button_specs = payload and (payload.card_buttons or payload.dictionary_buttons)
		if type(button_specs) ~= "table" or #button_specs == 0 then
			return nil
		end

		local widths = self:getButtonWidths(button_specs, content_width)
		local widgets = {}
		for index, item in ipairs(button_specs) do
			if index > 1 and item.separator_before ~= false then
				widgets[#widgets + 1] = LineWidget:new({
					background = Blitbuffer.COLOR_GRAY,
					dimen = Geom:new({ w = DICTIONARY_BUTTON_SEPARATOR_WIDTH, h = DICTIONARY_BUTTON_HEIGHT }),
				})
			end

			local spec = item.spec or {}
			local icon_file = spec.icon_file
			if
				not icon_file
				and (spec.plugin_icon or spec.icon)
				and self.plugin
				and type(self.plugin.getPluginIconFile) == "function"
			then
				icon_file = self.plugin:getPluginIconFile(spec.plugin_icon or spec.icon)
			end
			widgets[#widgets + 1] = DictionaryCardButton:new({
				text = spec.text,
				bold = spec.bold,
				icon = spec.icon,
				icon_file = icon_file,
				width = widths[index],
				height = DICTIONARY_BUTTON_HEIGHT,
				icon_width = DICTIONARY_ICON_SIZE,
				icon_height = DICTIONARY_ICON_SIZE,
				show_parent = self,
				callback = item.callback,
				hint = item.hint or spec.text,
			})
		end

		return HorizontalGroup:new(widgets)
	end

	function LookupPreviewPopup:useTabsMode()
		return self.plugin and type(self.plugin.useTabsMode) == "function" and self.plugin:useTabsMode()
	end

	function LookupPreviewPopup:showCardShadows()
		return popupShowsCardShadows(self)
	end

	function LookupPreviewPopup:getCardDimensions(card_height, header, buttons, page_type)
		local header_height = getWidgetSize(header).h or Screen:scaleBySize(46)
		local button_height = page_type == PAGE_TRANSLATION and TRANSLATION_BUTTON_HEIGHT or DICTIONARY_BUTTON_HEIGHT
		local button_gap = page_type == PAGE_TRANSLATION and TRANSLATION_BUTTON_GAP or DICTIONARY_BUTTON_GAP
		local buttons_height = buttons and (getWidgetSize(buttons).h or button_height) or 0
		local buttons_gap = buttons and button_gap or 0
		local html_height = math.max(
			MIN_HTML_HEIGHT,
			card_height
				- header_height
				- buttons_height
				- buttons_gap
				- CARD_PADDING_TOP
				- CARD_PADDING_BOTTOM
				- 2 * CARD_BORDER_SIZE
		)

		return html_height, buttons_gap
	end

	function LookupPreviewPopup:getCardRadius()
		if self.plugin and type(self.plugin.getCardRadius) == "function" then
			return self.plugin:getCardRadius()
		end
		return CARD_RADIUS
	end

	-- Puts a newly built card's content back where it was scrolled to. The page
	-- is set before the first paint, so it costs no extra rendering; if the card
	-- now has a different number of pages (another card height or font), the
	-- same proportion of the content is shown.
	local function restoreScroll(html_widget, saved)
		local box = html_widget.htmlbox_widget
		local count = box and box.page_count or 0
		if not saved or saved.page <= 1 or count <= 1 then
			return
		end

		local page = saved.page
		if saved.count ~= count then
			page = 1 + math.floor((saved.page - 1) * count / math.max(1, saved.count))
		end
		page = clamp(page, 1, count)
		if page ~= box.page_number then
			box:setPageNumber(page)
			html_widget:_updateScrollBar()
		end
	end

	-- `scroll_key` names the card and result being shown (see getCardScrollKey);
	-- the active card remembers each scroll under it.
	function LookupPreviewPopup:makeCard(payload, card_width, card_height, scroll_key, is_active)
		payload = payload or {}
		local content_width = math.max(1, card_width - 2 * CARD_PADDING_H - 2 * CARD_BORDER_SIZE)
		local header = self:makeHeader(payload, content_width, is_active)
		local buttons = self:makeDictionaryButtons(payload, content_width)
		local html_height, buttons_gap =
			self:getCardDimensions(card_height, header, buttons, payload.page_type)

		local html_widget = ScrollHtmlWidget:new({
			html_body = payload.html_body or "",
			is_xhtml = true,
			css = payload.css or FALLBACK_CSS,
			html_resource_directory = payload.html_resource_directory,
			default_font_size = self.plugin and self.plugin:getBodyFontSize() or Screen:scaleBySize(DEFAULT_TEXT_SIZE),
			width = content_width,
			height = html_height,
			scroll_bar_width = SCROLL_BAR_WIDTH,
			text_scroll_span = TEXT_SCROLL_SPAN,
			dialog = self.dialog,
			-- The active card's text can be held to look a word up, and its
			-- links followed (see the HoldReleaseText gesture of the popup).
			highlight_text_selection = is_active and true or false,
			html_link_tapped_callback = is_active and payload.link_callback or nil,
		})
		if scroll_key then
			local state = self.state
			local ok, err = pcall(restoreScroll, html_widget, getScrollPosition(state, scroll_key))
			if not ok then
				logger.warn("LookupPreview: could not restore the scroll position:", err)
			end
			if is_active then
				html_widget.scroll_callback = function()
					local box = html_widget.htmlbox_widget
					saveScrollPosition(state, scroll_key, box.page_number, box.page_count)
				end
			end
		end

		local content_items = {
			VerticalSpan:new({ width = CARD_PADDING_TOP }),
		}

		content_items[#content_items + 1] = HorizontalGroup:new({
			HorizontalSpan:new({ width = CARD_PADDING_H }),
			header,
			HorizontalSpan:new({ width = CARD_PADDING_H }),
		})
		content_items[#content_items + 1] = HorizontalGroup:new({
			HorizontalSpan:new({ width = CARD_PADDING_H }),
			html_widget,
			HorizontalSpan:new({ width = CARD_PADDING_H }),
		})

		if buttons then
			content_items[#content_items + 1] = VerticalSpan:new({ width = buttons_gap })
			content_items[#content_items + 1] = HorizontalGroup:new({
				HorizontalSpan:new({ width = CARD_PADDING_H }),
				buttons,
				HorizontalSpan:new({ width = CARD_PADDING_H }),
			})
		end
		content_items[#content_items + 1] = VerticalSpan:new({ width = CARD_PADDING_BOTTOM })

		local card_radius = self:getCardRadius()
		local card = LookupCardFrame:new({
			background = Blitbuffer.COLOR_WHITE,
			bordersize = CARD_BORDER_SIZE,
			color = CARD_BORDER_COLOR,
			radius = card_radius,
			square_top_left = self:useTabsMode()
				and card_radius ~= nil
				and card_radius > 0
				and payload.page_type == (self.plugin and self.plugin:getVisibleCards()[1] or PAGE_DICTIONARY),
			margin = 0,
			padding = 0,
			VerticalGroup:new(content_items),
		})
		card.html_widget = html_widget
		return card, Geom:new({ w = card_width, h = card_height })
	end

	function LookupPreviewPopup:makeRow(card_width, card_height)
		local row = CarouselRow:new({
			popup = self,
			active_index = self.active_index or PAGE_DICTIONARY,
			screen_width = Screen:getWidth(),
			card_width = card_width,
			card_height = card_height,
		})
		local row_size = getWidgetSize(row)
		return row, row_size.h or card_height
	end

	function LookupPreviewPopup:init()
		local screen_width = Screen:getWidth()
		local screen_height = Screen:getHeight()
		local height_ratio = self.plugin and self.plugin:getCardHeightRatio(self.state) or CARD_HEIGHT_RATIO
		local card_height = math.floor(screen_height * height_ratio)
		local card_width = math.max(CARD_MIN_WIDTH, math.floor(screen_width * CARD_WIDTH_RATIO))
		card_width = math.min(card_width, screen_width - 2 * CARD_EDGE_MARGIN)
		self.card_width = card_width
		self.card_height = card_height

		if IS_TOUCH_DEVICE then
			local range = Geom:new({ x = 0, y = 0, w = screen_width, h = screen_height })
			self.ges_events = {
				TapClose = { GestureRange:new({ ges = "tap", range = range }) },
				SwipePage = { GestureRange:new({ ges = "swipe", range = range }) },
				HoldTab = { GestureRange:new({ ges = "hold", range = range }) },
				-- Spreading two fingers expands the cards, pinching compacts them.
				SpreadCard = { GestureRange:new({ ges = "spread", range = range }) },
				PinchCard = { GestureRange:new({ ges = "pinch", range = range }) },
				-- Selecting text in the active card, as in KOReader's popup: the
				-- events go down to the card's HtmlBoxWidget, which only takes
				-- them inside its text, and on release the text is looked up.
				HoldStartText = { GestureRange:new({ ges = "hold", range = range }) },
				HoldPanText = { GestureRange:new({ ges = "hold_pan", range = range }) },
				HoldReleaseText = {
					GestureRange:new({ ges = "hold_release", range = range }),
					args = function(text)
						return self.plugin:lookUpHeldText(text)
					end,
				},
			}
		end

		-- Keys: Back closes; page turn buttons (and up/down) scroll the active
		-- card; left/right go to the previous or next card.
		if HAS_KEYS then
			local has_dpad = Device:hasDPad()
			self.key_events = {
				Close = { { Device.input.group.Back } },
				ScrollCardDown = { has_dpad and { "Down", "RPgFwd", "LPgFwd" } or Device.input.group.PgFwd },
				ScrollCardUp = { has_dpad and { "Up", "RPgBack", "LPgBack" } or Device.input.group.PgBack },
			}
			if has_dpad then
				self.key_events.NextCard = { { "Right" } }
				self.key_events.PrevCard = { { "Left" } }
			end
		end

		local tab_protrusion = self:useTabsMode() and math.max(0, TAB_TOUCH_HEIGHT - SIDE_TAB_BORDER_SIZE) or 0
		local shadow_extent = self:showCardShadows() and CARD_SHADOW_EXTENT or 0
		self.anchor_top = self:shouldAnchorTop(card_height + tab_protrusion + shadow_extent)
		local row, row_height = self:makeRow(card_width, card_height)
		self.card_container = row

		local y
		if self.anchor_top then
			y = CARD_EDGE_MARGIN
			self[1] = TopContainer:new({
				dimen = Screen:getSize(),
				VerticalGroup:new({
					VerticalSpan:new({ width = CARD_EDGE_MARGIN }),
					row,
				}),
			})
		else
			y = screen_height - CARD_EDGE_MARGIN - row_height - shadow_extent
			self[1] = BottomContainer:new({
				dimen = Screen:getSize(),
				VerticalGroup:new({
					row,
					VerticalSpan:new({ width = CARD_EDGE_MARGIN + shadow_extent }),
				}),
			})
		end

		local visible_height = row_height + shadow_extent
		self.visible_dimen = Geom:new({ x = 0, y = y, w = screen_width, h = visible_height })
	end

	function LookupPreviewPopup:closePageMenu()
		if self.page_menu then
			pcall(function()
				UIManager:close(self.page_menu)
			end)
			self.page_menu = nil
		end
	end

	function LookupPreviewPopup:getPageMenuAnchor()
		local screen_width = Screen:getWidth()
		local card_width = self.card_width or math.max(CARD_MIN_WIDTH, math.floor(screen_width * CARD_WIDTH_RATIO))
		card_width = math.min(card_width, screen_width - 2 * CARD_EDGE_MARGIN)

		-- The card's title, where the list opens below, aligned on its left.
		local active_x = math.floor((screen_width - card_width) / 2)
		local title_x = active_x + CARD_BORDER_SIZE + CARD_PADDING_H
		if self.state and self.state.parent then
			title_x = title_x + HEADER_MENU_WIDTH + HEADER_TITLE_MENU_GAP
		end
		local anchor = Geom:new({
			x = title_x,
			y = ((self.visible_dimen and self.visible_dimen.y) or CARD_EDGE_MARGIN)
				+ CARD_BORDER_SIZE
				+ CARD_PADDING_TOP,
			w = HEADER_MENU_WIDTH,
			h = HEADER_MENU_HEIGHT,
		})
		anchor.align_left = true
		return anchor
	end

	function LookupPreviewPopup:showPageMenu()
		self:closePageMenu()
		self.page_menu = SimplePageMenu:new({
			parent_popup = self,
			active_index = self.active_index or PAGE_DICTIONARY,
			anchor_dimen = self:getPageMenuAnchor(),
		})
		UIManager:show(self.page_menu)
		return true
	end

	function LookupPreviewPopup:getActiveCardDirtyDimen()
		local row_y = self.visible_dimen and self.visible_dimen.y or 0
		if self.card_container and self.card_container.getActiveCardDimen then
			return self.card_container:getActiveCardDimen(row_y)
		end
		return self.visible_dimen or Screen:getSize()
	end

	function LookupPreviewPopup:getActiveCardContentDirtyDimen()
		local row_y = self.visible_dimen and self.visible_dimen.y or 0
		if self.card_container and self.card_container.getActiveCardContentDimen then
			return self.card_container:getActiveCardContentDimen(row_y)
		end
		return self:getActiveCardDirtyDimen()
	end

	function LookupPreviewPopup:markDirty(mode, dimen)
		local dirty_mode = mode or "ui"
		local dirty_dimen = dimen or self.visible_dimen or Screen:getSize()
		UIManager:setDirty(self.dialog or self, function()
			return dirty_mode, dirty_dimen
		end)
	end

	function LookupPreviewPopup:rebuildVisibleCards()
		self:closePageMenu()

		if self.card_container and self.card_container.rebuildForPage then
			self.card_container:rebuildForPage(self.active_index or PAGE_DICTIONARY)
			self:markDirty("ui")
			return true
		end

		return false
	end

	function LookupPreviewPopup:updateCurrentPage(index)
		index = index or self.active_index or PAGE_DICTIONARY
		if index ~= self.active_index then
			return self:switchToPage(index)
		end

		if self.card_container and self.card_container.replaceActiveCard then
			self.card_container:replaceActiveCard()
			self:markDirty("partial", self:getActiveCardContentDirtyDimen())
			return true
		end

		return false
	end

	function LookupPreviewPopup:switchToPage(index)
		index = self.plugin:normalizeCard(index or PAGE_DICTIONARY)
		self:closePageMenu()
		self.active_index = index
		if self.state then
			self.state.active_index = index
		end

		if self.card_container and self.card_container.rebuildForPage then
			self.card_container:rebuildForPage(index)
			self:markDirty("ui")
			return true
		end

		return false
	end

	function LookupPreviewPopup:onShow()
		UIManager:setDirty(self.dialog or self, function()
			return "ui", self.visible_dimen or Screen:getSize()
		end)
	end

	function LookupPreviewPopup:onCloseWidget()
		UIManager:setDirty(self.dialog or self, function()
			return "partial", self.visible_dimen or Screen:getSize()
		end)
	end

	function LookupPreviewPopup:onClose()
		self:closePageMenu()
		UIManager:close(self)
		if not self.skip_close_callback and self.plugin then
			return self.plugin:closePreview(false)
		end
		return true
	end

	function LookupPreviewPopup:onTapClose(_arg, ges)
		if not (ges and ges.pos) then
			return false
		end

		if self.visible_dimen and ges.pos:notIntersectWith(self.visible_dimen) then
			return self:onClose()
		end

		if self.card_container and self.card_container.getSideTabPage then
			local page_index =
				self.card_container:getSideTabPage(ges.pos, self.visible_dimen and self.visible_dimen.y or 0)
			if page_index then
				return self.plugin:switchToPage(page_index)
			end
		end

		return false
	end

	-- Holding a side tab says what it shows. Elsewhere the hold is left alone.
	function LookupPreviewPopup:onHoldTab(_arg, ges)
		if not (ges and ges.pos and self.card_container and self.card_container.getSideTabPage) then
			return false
		end

		local page_index = self.card_container:getSideTabPage(ges.pos, self.visible_dimen and self.visible_dimen.y or 0)
		if page_index then
			local bounds = self.card_container.side_tab_bounds[page_index]
			local anchor = Geom:new({
				x = bounds.x,
				y = (self.visible_dimen and self.visible_dimen.y or 0) + bounds.y,
				w = bounds.w,
				h = bounds.h,
			})
			return showButtonHint(string.format(_("Show the %s card"), PAGE_TITLES[page_index]), anchor, self)
		end

		return false
	end

	-- A short message next to the card, where button hints show, instead of
	-- KOReader's notification at the top of the screen.
	function LookupPreviewPopup:showNote(text)
		return showButtonHint(text, nil, self, CARD_NOTE_TIMEOUT)
	end

	function LookupPreviewPopup:onSpreadCard()
		return self.plugin:setCardExpanded(true)
	end

	function LookupPreviewPopup:onPinchCard()
		return self.plugin:setCardExpanded(false)
	end

	function LookupPreviewPopup:onSwipePage(_arg, ges)
		if not ges or not ges.direction then
			return false
		end

		if ges.direction == "west" then
			return self:onNextPage()
		elseif ges.direction == "east" then
			return self:onPrevPage()
		end

		return false
	end

	local function activeHtml(popup)
		local card = popup.card_container and popup.card_container.active_card
		return card and card.html_widget
	end

	function LookupPreviewPopup:onScrollCardDown()
		local html = activeHtml(self)
		if html then
			html:onScrollDown()
		end
		return true
	end

	function LookupPreviewPopup:onScrollCardUp()
		local html = activeHtml(self)
		if html then
			html:onScrollUp()
		end
		return true
	end

	function LookupPreviewPopup:onNextCard()
		return self:onNextPage()
	end

	function LookupPreviewPopup:onPrevCard()
		return self:onPrevPage()
	end

	-- The next or previous card shown; nothing past either end.
	function LookupPreviewPopup:onNextPage()
		local index = self.plugin:getNeighborCard(self.active_index, 1)
		return index and self.plugin:switchToPage(index) or true
	end

	function LookupPreviewPopup:onPrevPage()
		local index = self.plugin:getNeighborCard(self.active_index, -1)
		return index and self.plugin:switchToPage(index) or true
	end
end
