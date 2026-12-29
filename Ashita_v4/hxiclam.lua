--[[
* Goal of this addon is to calculate weight and cost of items obtained through clamming.
*
* Used SlowedHaste HGather as a base for this addon: https://github.com/SlowedHaste/HGather
* Testing on local server: !pos -371 -1 -421 4
--]] addon.name = 'hxiclam';
addon.author = 'jimmy58663';
addon.version = '2.0.1';
addon.desc = 'HorizonXI clamming tracker addon.';
addon.link = 'https://github.com/jimmy58663/HXIClam';
addon.commands = {'/hxiclam'};

require('common');
local chat = require('chat');
local ffi = require('ffi');
local imgui = require('imgui');
local settings = require('settings');
local data = require('constants');

local logs = T {
    drop_log_dir = 'drops',
    turnin_log_dir = 'turnins',
    char_name = nil
};

-- Default Settings
local default_settings = T {
    visible = T {true},
    opacity = T {1.0},
    padding = T {1.0},
    scale = T {1.0},
    -- Filled from the built-in lists by seed_lists(). They must stay empty here: the settings
    -- library tops up shorter saved lists from these defaults, which would bring removed items back.
    item_index = {},
    item_weight_index = {},
    lists_seeded = false,
    font_scale = T {1.0},
    enable_logging = T {true},

    -- Clamming Display Settings
    clamming = T {bucket_cost = T {500}, bucket_subtract = T {true}},

    -- Resets the session profit every time the addon is loaded/reloaded (the bucket is kept).
    reset_on_load = T {true},

    -- Window behaviour
    lock_window = T {false}, -- stops the window from being dragged
    bibiki_only = T {true}, -- always show the window in Bibiki Bay and hide it everywhere else
    auto_hide_minutes = T {0}, -- hide the window after this many minutes without clamming (0 = never)

    -- Gil/hour clock: stop counting after this many idle minutes so AFK time doesn't drag it down
    gph_pause_idle = T {true},
    gph_pause_minutes = T {10},

    -- Profit tracking
    -- session_profit resets with /hxiclam reset (or clear), lifetime_profit never resets
    -- unless you explicitly run /hxiclam reset lifetime
    session_profit = 0,
    lifetime_profit = 0,
    -- epoch seconds of the first clamming action this session (0 = not started yet).
    -- Used for the gil per hour display.
    session_start = 0,
    -- newest first, max 10 entries of {profit = <gil>, ended = <epoch seconds>}
    session_history = {},

    -- Clamming skill (HorizonXI custom skill). The server only reports it through chat
    -- ("Your clamming skill has increased by 0.1 raising it to 0.6."), so it is parsed
    -- from that message and saved here. /hxiclam skill <value> sets it manually.
    clamming_skill = 0,

    -- Items whose "last found" date/time is shown in the window (lowercase item names).
    rare_items = {}, -- filled by seed_lists()
    -- epoch seconds each rare item was last dug up, keyed by item name
    last_found = {},
    -- (old per-item fields, only kept so they can be migrated into last_found)
    last_tropical_clam = 0,
    last_oxblood = 0,
    last_jacknife = 0,
    time_format_idx = 1, -- see time_formats below
    show_relative_time = T {false}, -- append "(2h 15m ago)" to the last found times

    -- Which rows are shown in the window
    show_header = T {true},
    show_checkmark = T {true},
    show_bucket_weight = T {true},
    show_dig_timer = T {true},
    show_bucket_profit = T {true},
    show_session_profit = T {true},
    show_gph = T {true},
    show_reset_button = T {true}, -- "Reset Session" button in the window
    reset_confirm = T {true}, -- the button needs a second click within 3 seconds
    show_prev_sessions = T {true},
    prev_sessions_shown = T {10},
    prev_sessions_kept = T {50}, -- how many finished sessions are saved (oldest are dropped)
    prev_sessions_skill = T {true}, -- show skill gained per hour / this session on each row
    prev_sessions_remove_buttons = T {false}, -- small x button on each row in the window
    show_skill = T {true},
    show_skill_rank = T {true},
    show_rare_items = T {true},
    show_lifetime = T {true},
    show_skillups_per_hour = T {true}, -- skill-ups per hour line under the clamming skill
    show_share_button = T {true}, -- "Share" button in the window
    show_settings_button = T {true}, -- "Settings" button in the window (opens /hxiclam)

    -- NPC sell prices: when you sell (or price check) an item at an NPC vendor, the price the NPC
    -- pays is read from the game and the item's price in the Item Price list is updated.
    npc_price_track = T {true},
    npc_price_only_listed = T {true}, -- only update items already in the Item Price list
    npc_price_chat = T {true}, -- print a line in chat when a price is updated
    npc_prices = {}, -- last seen NPC price per item: name -> {price = <gil each>, seen = <epoch>}

    -- Message when the tracked weight goes over the bucket capacity (the bucket broke)
    broken_warn_text = T {'Bucket broken! Go back for a new bucket.'},
    show_characters = T {false}, -- collapsible list of your other characters in the window

    -- Collapsible sections (click the header to open/close, like Bucket Items)
    prev_sessions_collapsible = T {true},
    rare_collapsible = T {true},

    -- Skill-ups this session (reset with the session). Used for skill-ups per hour.
    session_skillups = 0,
    session_skill_gain = 0,

    -- "Consider turning in bucket" warning when the bucket weight turns the warning/critical color
    turnin_warn = T {true},
    turnin_warn_level = 2, -- 1 = at the warning (yellow) limit, 2 = at the critical (red) limit
    turnin_warn_chat = T {true}, -- also print it in the chat log once per bucket
    turnin_warn_sound = T {false}, -- also play a sound once per bucket
    turnin_warn_tone = 'retro_accomplished.wav',
    turnin_warn_color = {1.0, 0.3, 0.3, 1.0},

    -- Sound volume (0-100). The wav is copied at this volume into the cache folder and played.
    tone_volume = T {100},
    turnin_warn_volume = T {100},

    -- Share (send your stats to a chat channel, like infomanager)
    share_channels = {say = false, party = true, ls = false, ls2 = false,
                      shout = false, yell = false, tell = false},
    share_tell_target = T {''},
    share_prefix = T {'[Clamming]'},
    share_bucket_weight = T {true},
    share_bucket_value = T {true},
    share_bucket_items = T {false},
    share_session_profit = T {true},
    share_gph = T {true},
    share_prev_session = T {false},
    share_skill = T {true},
    share_skillups = T {false},
    share_lifetime = T {false},
    share_last_found = T {false},

    -- Per item report (the items currently in the bucket)
    items_enabled = T {true},
    items_collapsible = T {false}, -- put the report under a collapsible header
    items_show_name = T {true},
    items_name_style = 1, -- 1 Title Case, 2 lowercase, 3 UPPERCASE
    items_show_count = T {true},
    items_show_weight = T {true},
    items_weight_mode = 1, -- 1 stack total, 2 each, 3 both
    items_show_value = T {true},
    items_value_mode = 1, -- 1 stack total, 2 price each, 3 both
    items_show_totals = T {true},
    items_sort_by = 1, -- 1 name, 2 count, 3 value, 4 weight
    items_sort_desc = T {false},
    items_hide_zero = T {false}, -- hide items worth 0g
    items_min_value = T {0}, -- hide item stacks worth less than this
    items_max_rows = T {0}, -- 0 = show every item
    items_highlight = T {true}, -- color stacks worth at least items_highlight_min
    items_highlight_min = T {5000},

    bucket = {},
    bucket_weight = 0,
    bucket_capacity = 50,
    bucket_active = false, -- true from getting a clamming kit until it is turned in / lost
    bucket_weight_warn_threshold = T {20},
    bucket_weight_crit_threshold = T {7},
    bucket_weight_font_scale = T {1.0},

    -- Warning line for big buckets (e.g. 200 ponze buckets break easily)
    bucket_break_warn = T {true},
    bucket_break_capacity = T {200}, -- warn when the bucket capacity is at least this
    bucket_break_color = {1.0, 0.5, 0.0, 1.0},

    last_dig = 0,
    dig_timer_countdown = true,

    enable_tone = T {true},
    tone = 'clam.wav',

    -- Screen flash when the dig timer runs out and you can dig again
    flash_enabled = T {false},
    flash_color = {1.0, 1.0, 1.0, 1.0},
    flash_alpha = T {0.35}, -- peak opacity of the flash
    flash_duration = T {500}, -- milliseconds per pulse
    flash_pulses = T {1}, -- how many times it flashes

    enable_bucket_total_color = T {false},
    mid_value_bucket_threshold = T {1000},
    high_value_bucket_threshold = T {5000},

    -- Theme (see the Theme tab). These colors are what the presets fill in.
    use_theme = T {true},
    theme_name = 'Default',
    theme_editor = T {false}, -- also apply the theme to the editor window
    window_rounding = T {0.0},
    window_border = T {false},
    window_bg_color = {0.06, 0.06, 0.06, 0.94},
    text_color = {1.0, 1.0, 1.0, 1.0},
    border_color = {0.43, 0.43, 0.50, 0.50},
    separator_color = {0.43, 0.43, 0.50, 0.50},
    check_on_color = {0.0, 1.0, 0.0, 1.0}, -- bucket in use
    check_off_color = {1.0, 0.0, 0.0, 1.0}, -- bucket not in use
    bucket_weight_warn_color = {1.0, 1.0, 0.0, 1.0}, -- yellow
    bucket_weight_crit_color = {1.0, 0.0, 0.0, 1.0}, -- red
    dig_timer_ready_color = {0.0, 1.0, 0.0, 1.0}, -- green
    negative_value_bucket_color = {1.0, 0.0, 0.0, 1.0}, -- red
    mid_value_bucket_color = {1.0, 1.0, 0.0, 1.0}, -- yellow
    high_value_bucket_color = {0.0, 1.0, 0.0, 1.0}, -- green
    item_highlight_color = {1.0, 0.85, 0.2, 1.0}
};

-- HXIClam Variables
local hxiclam = T {
    settings = settings.load(default_settings),

    -- Editor variables..
    editor = T {is_open = T {false}},
    theme_pick = 1, -- preset selected in the Theme tab combo
    rare_buf = nil, -- text buffer of the rare items editor
    reset_confirm_until = 0, -- clock ms until which the window reset button asks to confirm

    last_attempt = ashita.time.clock()['ms'],
    bibiki_shown_for = nil, -- character the window was opened for on this visit to Bibiki Bay
    force_show = T {false}, -- show the window outside Bibiki Bay until it is hidden again (not saved)
    pricing = T {},
    weights = T {},

    debug_mode = false,
    debug_count = 0,
    debug_limit = 25,
    play_tone = false,
    flash_pending = false, -- set on each dig, fires the flash once the dig timer is ready
    flash_start = 0, -- clock ms the current flash started (0 = not flashing)

    -- wall clock seconds (os.time()) of the last clamming action, survives reloads/restarts
    last_activity = 0,

    turnin_warned = false, -- the "consider turning in" chat/sound already fired for this bucket
    broken_warned = false, -- the "bucket broken" chat/sound already fired for this bucket
    npc_sell = nil, -- {item_id, index, count} of the last NPC sell price query (packet 0x084)
    share_status = nil, -- last share result, shown in the Share tab/popup
    share_next = 0, -- os.clock() time when the next share is allowed
    share_popup_tell = T {''}, -- tell name typed in the window's share popup
    characters = nil, -- cached list read from the characters file (nil = read again)
    characters_read = 0, -- os.clock() of the last read

    available_tones = T {}, -- file names in the tones folder
    bucket_loaded_for = nil, -- character whose files are loaded (nil = not logged in)
    reset_pending = false -- just loaded: apply reset_on_load once the character is known
};

local MAX_HEIGHT_IN_LINES = 30;
local BIBIKI_BAY_ZONE_ID = 4;
local DIG_SECONDS = 10; -- wait between two digs

----------------------------------------------------------------------------------------------------
-- Helper functions
----------------------------------------------------------------------------------------------------
local function split(inputstr, sep)
    if sep == nil then sep = '%s'; end
    local t = {};
    for str in string.gmatch(inputstr, '([^' .. sep .. ']+)') do
        table.insert(t, str);
    end
    return t;
end

local function trim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')); end

-- "high-quality crab shell" -> "High-Quality Crab Shell"
local function title_case(s)
    return (s:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b; end));
end

----------------------------------------------------------------------------------------------------
-- Format numbers with commas
-- https://stackoverflow.com/questions/10989788/format-integer-in-lua
----------------------------------------------------------------------------------------------------
local function format_int(number)
    if (string.len(number) < 4) then return number end
    if (number ~= nil and number ~= '' and type(number) == 'number') then
        local _, _, minus, int, fraction =
            tostring(number):find('([-]?)(%d+)([.]?%d*)');

        -- we sometimes get a nil int from the above tostring, just return number in those cases
        if (int == nil) then return number end

        -- reverse the int-string and append a comma to all blocks of 3 digits
        int = int:reverse():gsub("(%d%d%d)", "%1,");

        -- reverse the int-string back remove an optional comma and put the
        -- optional minus and fractional part back
        return minus .. int:reverse():gsub("^,", "") .. fraction;
    else
        return 'NaN';
    end
end

-- "2h 15m ago"
local function format_ago(seconds)
    if (seconds < 60) then return 'just now'; end
    if (seconds < 3600) then
        return ('%dm ago'):format(math.floor(seconds / 60));
    end
    if (seconds < 86400) then
        return ('%dh %dm ago'):format(math.floor(seconds / 3600),
                                      math.floor((seconds % 3600) / 60));
    end
    return ('%dd %dh ago'):format(math.floor(seconds / 86400),
                                  math.floor((seconds % 86400) / 3600));
end

-- Date/time formats (os.date) offered for the "last found" rows
local time_formats = {
    '%m/%d/%Y %H:%M:%S', '%m/%d %H:%M', '%I:%M %p', '%b %d, %I:%M %p',
    '%Y-%m-%d %H:%M'
};

local function last_found_text(epoch)
    epoch = tonumber(epoch) or 0;
    if (epoch == 0) then return '--'; end

    local fmt = time_formats[tonumber(hxiclam.settings.time_format_idx) or 1] or
                    time_formats[1];
    local text = os.date(fmt, epoch);
    if (hxiclam.settings.show_relative_time[1]) then
        text = text .. ' (' .. format_ago(os.time() - epoch) .. ')';
    end
    return text;
end

-- HELM style ranks, 10 skill levels per rank (same as chocobo digging ranks).
local skill_ranks = {
    'Amateur', 'Recruit', 'Initiate', 'Novice', 'Apprentice', 'Journeyman',
    'Craftsman', 'Artisan', 'Adept', 'Veteran', 'Expert'
};

local function skill_rank(skill)
    local idx = math.floor((tonumber(skill) or 0) / 10) + 1;
    return skill_ranks[math.min(idx, #skill_ranks)];
end

local function push_scaled_font(scale)
    if (type(scale) ~= 'number' or scale == 1.0) then return false; end
    if (type(imgui.PushFont) ~= 'function' or type(imgui.PopFont) ~= 'function' or
        type(imgui.GetFont) ~= 'function' or type(imgui.GetFontSize) ~=
        'function') then return false; end

    local font = imgui.GetFont();
    if (font == nil) then return false; end

    local font_size = imgui.GetFontSize();
    if (type(font_size) ~= 'number' or font_size <= 0) then return false; end

    local dpi_scale = 1.0;
    if (type(imgui.GetWindowDpiScale) == 'function') then
        local window_dpi_scale = imgui.GetWindowDpiScale();
        if (type(window_dpi_scale) == 'number' and window_dpi_scale > 0) then
            dpi_scale = window_dpi_scale;
        end
    end

    local font_size_unscaled = font_size / dpi_scale;
    imgui.PushFont(font, font_size_unscaled * scale);
    return true;
end

-- Combo box over a list of strings. Returns the newly picked index, or nil if nothing changed.
local function combo_pick(label, current_idx, options)
    local picked = nil;
    if (imgui.BeginCombo(label, options[current_idx] or '')) then
        for i, text in ipairs(options) do
            local is_selected = (i == current_idx);
            if (imgui.Selectable(text .. '##' .. i, is_selected)) then
                picked = i;
            end
            if (is_selected) then imgui.SetItemDefaultFocus(); end
        end
        imgui.EndCombo();
    end
    return picked;
end

local function write_log(logtype, item)
    -- Current log types supported are drop and turnin
    local logdir = nil
    if logtype == 'drop' then
        logdir = logs.drop_log_dir;
    elseif logtype == 'turnin' then
        logdir = logs.turnin_log_dir;
    end

    local datetime = os.date('*t');
    local log_file_name = ('%s_%.4u.%.2u.%.2u.log'):fmt(logs.char_name,
                                                        datetime.year,
                                                        datetime.month,
                                                        datetime.day);
    local full_directory = ('%s/addons/hxiclam/logs/%s/'):fmt(
                               AshitaCore:GetInstallPath(), logdir);

    if (not ashita.fs.exists(full_directory)) then
        ashita.fs.create_dir(full_directory);
    end

    local file = io.open(('%s/%s'):fmt(full_directory, log_file_name), 'a');
    if (file ~= nil) then
        local filedata = ('%s, %s\n'):fmt(os.date('[%H:%M:%S]'), item);
        file:write(filedata);
        file:close();
    end
end

----------------------------------------------------------------------------------------------------
-- Themes
-- A preset copies its colors into the editable color settings (Theme tab), so a preset is a
-- starting point you can tweak. Editing any color switches the theme name to "Custom".
----------------------------------------------------------------------------------------------------
local function make_theme(name, c)
    return {
        name = name,
        colors = {
            window_bg_color = c.bg,
            text_color = c.text,
            border_color = c.border,
            separator_color = c.sep or c.border,
            check_on_color = c.on,
            check_off_color = c.off,
            bucket_weight_warn_color = c.warn,
            bucket_weight_crit_color = c.crit,
            dig_timer_ready_color = c.ready,
            negative_value_bucket_color = c.neg or c.crit,
            mid_value_bucket_color = c.mid or c.warn,
            high_value_bucket_color = c.high or c.ready,
            item_highlight_color = c.hl or c.warn
        }
    };
end

local themes = {
    make_theme('Default', {
        bg = {0.06, 0.06, 0.06, 0.94},
        text = {1.0, 1.0, 1.0, 1.0},
        border = {0.43, 0.43, 0.50, 0.50},
        on = {0.0, 1.0, 0.0, 1.0},
        off = {1.0, 0.0, 0.0, 1.0},
        warn = {1.0, 1.0, 0.0, 1.0},
        crit = {1.0, 0.0, 0.0, 1.0},
        ready = {0.0, 1.0, 0.0, 1.0},
        hl = {1.0, 0.85, 0.2, 1.0}
    }), make_theme('Dark', {
        bg = {0.08, 0.08, 0.09, 1.0},
        text = {0.92, 0.92, 0.92, 1.0},
        border = {0.22, 0.22, 0.25, 1.0},
        on = {0.2, 0.9, 0.3, 1.0},
        off = {0.95, 0.3, 0.3, 1.0},
        warn = {1.0, 0.8, 0.2, 1.0},
        crit = {1.0, 0.35, 0.35, 1.0},
        ready = {0.3, 0.95, 0.4, 1.0},
        hl = {1.0, 0.85, 0.3, 1.0}
    }), make_theme('Light', {
        bg = {0.95, 0.95, 0.93, 1.0},
        text = {0.10, 0.10, 0.10, 1.0},
        border = {0.60, 0.60, 0.60, 1.0},
        on = {0.0, 0.55, 0.1, 1.0},
        off = {0.8, 0.1, 0.1, 1.0},
        warn = {0.75, 0.5, 0.0, 1.0},
        crit = {0.8, 0.1, 0.1, 1.0},
        ready = {0.0, 0.55, 0.1, 1.0},
        hl = {0.7, 0.45, 0.0, 1.0}
    }), make_theme('Midnight', {
        bg = {0.04, 0.06, 0.14, 0.95},
        text = {0.80, 0.88, 1.0, 1.0},
        border = {0.20, 0.30, 0.60, 1.0},
        on = {0.3, 1.0, 0.7, 1.0},
        off = {1.0, 0.4, 0.45, 1.0},
        warn = {1.0, 0.85, 0.3, 1.0},
        crit = {1.0, 0.4, 0.45, 1.0},
        ready = {0.3, 1.0, 0.7, 1.0},
        hl = {0.6, 0.8, 1.0, 1.0}
    }), make_theme('Forest', {
        bg = {0.05, 0.10, 0.06, 0.95},
        text = {0.85, 0.95, 0.80, 1.0},
        border = {0.25, 0.50, 0.25, 1.0},
        on = {0.5, 1.0, 0.4, 1.0},
        off = {1.0, 0.45, 0.35, 1.0},
        warn = {0.95, 0.85, 0.3, 1.0},
        crit = {1.0, 0.4, 0.3, 1.0},
        ready = {0.5, 1.0, 0.4, 1.0},
        hl = {0.95, 0.9, 0.4, 1.0}
    }), make_theme('Crimson', {
        bg = {0.12, 0.03, 0.04, 0.95},
        text = {1.0, 0.88, 0.85, 1.0},
        border = {0.60, 0.15, 0.15, 1.0},
        on = {0.4, 1.0, 0.5, 1.0},
        off = {1.0, 0.3, 0.3, 1.0},
        warn = {1.0, 0.75, 0.3, 1.0},
        crit = {1.0, 0.3, 0.3, 1.0},
        ready = {0.4, 1.0, 0.5, 1.0},
        hl = {1.0, 0.8, 0.4, 1.0}
    }), make_theme('Terminal', {
        bg = {0.0, 0.0, 0.0, 0.95},
        text = {0.25, 1.0, 0.35, 1.0},
        border = {0.10, 0.50, 0.15, 1.0},
        on = {0.4, 1.0, 0.4, 1.0},
        off = {1.0, 0.25, 0.25, 1.0},
        warn = {1.0, 1.0, 0.0, 1.0},
        crit = {1.0, 0.2, 0.2, 1.0},
        ready = {0.4, 1.0, 0.4, 1.0},
        hl = {0.0, 1.0, 1.0, 1.0}
    })
};

local theme_names = {};
for i, t in ipairs(themes) do theme_names[i] = t.name; end

local function copy_color(c) return {c[1], c[2], c[3], c[4]}; end

-- Copies a preset into the color settings. Returns false if the name isn't a preset.
local function apply_theme(name)
    for _, t in ipairs(themes) do
        if (t.name:lower() == tostring(name):lower()) then
            hxiclam.settings.theme_name = t.name;
            for key, color in pairs(t.colors) do
                hxiclam.settings[key] = copy_color(color);
            end
            return true;
        end
    end
    return false;
end

-- Pushes the theme's style colors/vars. Call right before imgui.Begin and pass the returned
-- counts to pop_theme right after imgui.End.
local function push_theme(for_editor)
    local s = hxiclam.settings;
    local colors, vars = 0, 0;

    if (for_editor and not s.theme_editor[1]) then return 0, 0; end

    if (s.use_theme[1]) then
        local function pc(col, color)
            if (col ~= nil and type(color) == 'table') then
                imgui.PushStyleColor(col, color);
                colors = colors + 1;
            end
        end
        pc(ImGuiCol_WindowBg, s.window_bg_color);
        pc(ImGuiCol_Text, s.text_color);
        pc(ImGuiCol_Border, s.border_color);
        pc(ImGuiCol_Separator, s.separator_color);
    end

    if (ImGuiStyleVar_WindowRounding ~= nil) then
        imgui.PushStyleVar(ImGuiStyleVar_WindowRounding, s.window_rounding[1]);
        vars = vars + 1;
    end
    if (ImGuiStyleVar_WindowBorderSize ~= nil) then
        imgui.PushStyleVar(ImGuiStyleVar_WindowBorderSize,
                           s.window_border[1] and 1.0 or 0.0);
        vars = vars + 1;
    end
    return colors, vars;
end

local function pop_theme(colors, vars)
    if (vars > 0) then imgui.PopStyleVar(vars); end
    if (colors > 0) then imgui.PopStyleColor(colors); end
end

-- Fills the item and last found lists the first time a character uses the addon (or after a
-- settings reset). Lists that already have entries are left alone.
local function seed_lists()
    local s = hxiclam.settings;
    if (s.lists_seeded) then return; end
    local function seed(key, defaults)
        if (type(s[key]) == 'table' and next(s[key]) ~= nil) then return; end
        s[key] = {};
        for i, line in ipairs(defaults) do s[key][i] = line; end
    end
    seed('item_index', data.ItemIndex);
    seed('item_weight_index', data.ItemWeightIndex);
    seed('rare_items', {'tropical clam', 'oxblood', 'jacknife'});
    s.lists_seeded = true;
end

-- True when a dug up item is the given last found item. The game puts a measure word in front of
-- some items ("piece of oxblood"), so the name also matches without it.
local function is_rare_item(item, name)
    return item == name or item:match('^%a+ of (.+)$') == name;
end

-- Older versions stored the last found times of three fixed items in their own settings.
-- Moves them into the last_found table (only fills entries that are still empty).
local function migrate_last_found()
    local s = hxiclam.settings;
    if (type(s.last_found) ~= 'table') then s.last_found = {}; end

    local old = {
        ['tropical clam'] = 'last_tropical_clam',
        ['oxblood'] = 'last_oxblood',
        ['jacknife'] = 'last_jacknife'
    };
    for name, key in pairs(old) do
        local epoch = tonumber(s[key]) or 0;
        if (epoch > 0 and (tonumber(s.last_found[name]) or 0) == 0) then
            s.last_found[name] = epoch;
        end
    end
end

----------------------------------------------------------------------------------------------------
-- Core functions
----------------------------------------------------------------------------------------------------
--[[
* Prints the addon help information.
*
* @param {boolean} isError - Flag if this function was invoked due to an error.
--]]
local function print_help(isError)
    -- Print the help header..
    if (isError) then
        print(chat.header(addon.name):append(chat.error(
                                                 'Invalid command syntax for command: '))
                  :append(chat.success('/' .. addon.name)));
    else
        print(
            chat.header(addon.name):append(chat.message('Available commands:')));
    end

    local cmds = T {
        {'/hxiclam', 'Toggles the HXIClam editor.'},
        {'/hxiclam edit', 'Toggles the HXIClam editor.'},
        {'/hxiclam help', 'Lists these commands.'},
        {
            '/hxiclam debug',
            'Toggles chat mode debug output for troubleshooting.'
        }, {'/hxiclam save', 'Saves the current settings to disk.'},
        {'/hxiclam reload', 'Reloads the current settings from disk.'},
        {'/hxiclam reset', 'Resets the session profit (lifetime profit is kept).'},
        {'/hxiclam reset lifetime', 'Resets the lifetime profit.'},
        {'/hxiclam clear', 'Clears the HXIClam bucket and resets session profit.'},
        {'/hxiclam clear bucket', 'Clears the HXIClam bucket stats.'},
        {'/hxiclam clear session', 'Resets the session profit.'},
        {'/hxiclam bucket on', 'Marks the bucket as in use (if the status is wrong).'},
        {'/hxiclam bucket off', 'Marks the bucket as not in use.'},
        {'/hxiclam bucket rebuild', 'Rebuilds the bucket contents from the activity log.'},
        {'/hxiclam skill <value>', 'Manually sets the tracked clamming skill.'},
        {'/hxiclam share', 'Shares your stats to the channels ticked in the Share tab.'},
        {'/hxiclam share <s|p|l|l2|sh|yell>', 'Shares your stats to that channel.'},
        {'/hxiclam share t <name>', 'Shares your stats in a tell.'},
        {'/hxiclam theme [name]', 'Applies a theme preset (no name lists them).'},
        {'/hxiclam items [on|off]', 'Shows/hides the per item report (no argument toggles).'},
        {'/hxiclam show', 'Shows the HXIClam information (also outside Bibiki Bay, until you hide it).'},
        {'/hxiclam hide', 'Hides the HXIClam information.'},
        {'/hxiclam update', 'Updates the HXIClam item pricing and weight info.'},
        {'/hxiclam update pricing', 'Updates the HXIClam item pricing info.'},
        {'/hxiclam update weights', 'Updates the HXIClam item weight info.'}
    };

    -- Print the command list..
    cmds:ieach(function(v)
        print(chat.header(addon.name):append(chat.error('Usage: ')):append(
                  chat.message(v[1]):append(' - ')):append(chat.color1(6, v[2])));
    end);
end

-- Rebuilds the price lookup from the "name:price" lines in the settings. The lookup is cleared
-- first so items that were removed from the list in the editor stop being priced.
local function update_pricing()
    hxiclam.pricing = T {};
    for _, line in pairs(hxiclam.settings.item_index) do
        local parts = split(line, ':');
        if (parts[1] ~= nil and parts[2] ~= nil) then
            -- half typed or bad values (raw text mode) count as 0
            hxiclam.pricing[trim(parts[1]):lower()] = tonumber(trim(parts[2])) or 0;
        end
    end
end

-- Same as update_pricing, for the "name:weight" lines. Also recalculates the bucket weight.
local function update_weights()
    hxiclam.weights = T {};
    for _, line in pairs(hxiclam.settings.item_weight_index) do
        local parts = split(line, ':');
        if (parts[1] ~= nil and parts[2] ~= nil) then
            hxiclam.weights[trim(parts[1]):lower()] = tonumber(trim(parts[2])) or 0;
        end
    end

    hxiclam.settings.bucket_weight = 0;
    for k, v in pairs(hxiclam.settings.bucket) do
        if (hxiclam.weights[k] ~= nil) then
            -- weight is per item, so multiply by how many of that item are in the bucket
            hxiclam.settings.bucket_weight =
                hxiclam.settings.bucket_weight + hxiclam.weights[k] * v;
        end
    end
end

----------------------------------------------------------------------------------------------------
-- NPC sell prices
-- When an item is sold to an NPC vendor the client sends packet 0x084 (item, inventory index, count)
-- and the server answers with 0x03D (price, inventory index, type, count). On HorizonXI that answer
-- is the appraisal (type 0) and its price is for ONE item, so the price updates as soon as you pick
-- the item in the sell menu. (Retail also sends a type 1 with the total for the stack.)
-- The price is saved in npc_prices and written into the Item Price list.
----------------------------------------------------------------------------------------------------
local function pk_u8(d, o) return d:byte(o + 1) or 0; end
local function pk_u16(d, o) return pk_u8(d, o) + pk_u8(d, o + 1) * 256; end
local function pk_u32(d, o) return pk_u16(d, o) + pk_u16(d, o + 2) * 65536; end

-- The name the price list uses for an item id (log name like "handful of fish scales", or the
-- item name). Returns name, is_listed.
local function npc_item_name(item_id)
    local res = nil;
    pcall(function()
        res = AshitaCore:GetResourceManager():GetItemById(item_id);
    end);
    if (res == nil) then return nil, false; end

    local names = {};
    local function add(n)
        if (type(n) == 'string' and n ~= '') then
            n = trim(n:lower()):gsub('^an? ', '');
            table.insert(names, n);
        end
    end
    pcall(function() add(res.LogNameSingular[1]); end);
    pcall(function() add(res.Name[1]); end);

    for _, n in ipairs(names) do
        if (hxiclam.pricing[n] ~= nil) then return n, true; end
    end
    return names[1], false;
end

-- Writes "name:price" into the Item Price list (replacing the old line) and refreshes pricing.
local function set_item_price(name, price)
    local list = hxiclam.settings.item_index;
    local found = false;
    for i, line in ipairs(list) do
        local parts = split(line, ':');
        if (parts[1] ~= nil and trim(parts[1]):lower() == name) then
            list[i] = ('%s:%d'):format(name, price);
            found = true;
        end
    end
    if (not found) then table.insert(list, ('%s:%d'):format(name, price)); end
    table.sort(list);
    update_pricing();
end

local function npc_price_seen(item_id, total, count)
    local s = hxiclam.settings;
    if (not s.npc_price_track[1]) then return; end
    if (item_id == nil or item_id == 0 or item_id == 0xFFFF) then return; end
    count = math.max(1, tonumber(count) or 1);
    if (total <= 0) then return; end

    local name, listed = npc_item_name(item_id);
    if (name == nil) then return; end

    local each = math.floor(total / count + 0.5);
    if (type(s.npc_prices) ~= 'table') then s.npc_prices = {}; end
    s.npc_prices[name] = {price = each, seen = os.time()};

    -- Items that aren't tracked are skipped without a chat message.
    if (s.npc_price_only_listed[1] and not listed) then return; end

    local old = tonumber(hxiclam.pricing[name]);
    if (old ~= each) then
        set_item_price(name, each);
        settings.save();
        if (s.npc_price_chat[1]) then
            print(chat.header(addon.name):append(chat.message(
                                                     ('NPC pays %sg each for %s (was %s). Item price updated.'):format(
                                                         format_int(each),
                                                         title_case(name),
                                                         old ~= nil and
                                                             (format_int(old) .. 'g') or
                                                             'not listed'))));
        end
    end
end

local function update_tones()
    hxiclam.available_tones = T {};
    local tone_path = ("%stones/"):format(addon.path);
    local cmd = 'dir "' .. tone_path .. '" /B';
    local list = io.popen(cmd);
    if (list == nil) then return; end
    for file in list:lines() do
        if (file:lower():match('%.wav$')) then
            table.insert(hxiclam.available_tones, file);
        end
    end
    list:close();
end

-- Adds (or subtracts, if negative) gil to both the session and lifetime profit.
local function add_profit(amount)
    hxiclam.settings.session_profit = (hxiclam.settings.session_profit or 0) +
                                          amount;
    hxiclam.settings.lifetime_profit = (hxiclam.settings.lifetime_profit or 0) +
                                           amount;
end

-- Idle seconds after which the gil/hour clock pauses, or nil if it never pauses.
local function idle_limit_seconds()
    if (not hxiclam.settings.gph_pause_idle[1]) then return nil; end
    return math.max(1, hxiclam.settings.gph_pause_minutes[1]) * 60;
end

-- Seconds the session clock has run, or nil if under a minute.
-- The clock runs from the first clamming action of the session. If "pause when idle" is on and
-- you've been idle longer than the pause minutes, the clock stops at your last activity.
-- record_activity() then leaves that idle time out for good once you start clamming again.
local function session_elapsed()
    local start = tonumber(hxiclam.settings.session_start) or 0;
    if (start == 0) then return nil; end

    local now = os.time();
    local stop = now;
    local idle_limit = idle_limit_seconds();
    if (idle_limit ~= nil and hxiclam.last_activity > 0 and
        (now - hxiclam.last_activity) > idle_limit) then
        stop = hxiclam.last_activity;
    end

    local elapsed = stop - start;
    if (elapsed < 60) then return nil; end -- wait a minute before showing a rate
    return elapsed;
end

-- Gil per hour for the current session, or nil if there isn't enough time yet to be meaningful.
local function session_gil_per_hour()
    local elapsed = session_elapsed();
    if (elapsed == nil) then return nil; end

    local rate = (hxiclam.settings.session_profit or 0) * 3600 / elapsed;
    if (rate < 0) then return math.ceil(rate); end
    return math.floor(rate);
end

-- Skill-ups per hour and skill gained per hour this session, or nil for the first minute.
local function session_skillups_per_hour()
    local elapsed = session_elapsed();
    if (elapsed == nil) then return nil, nil; end
    local count = tonumber(hxiclam.settings.session_skillups) or 0;
    local gain = tonumber(hxiclam.settings.session_skill_gain) or 0;
    return count * 3600 / elapsed, gain * 3600 / elapsed;
end

-- Resets ONLY the session profit. Lifetime profit is untouched.
local function clear_session()
    hxiclam.last_attempt = ashita.time.clock()['ms'];

    -- Remember the finished session (skip empty ones) before zeroing it.
    -- gph is the session's final gil/hour (nil if it lasted under a minute).
    local profit = hxiclam.settings.session_profit or 0;
    local skill_gain = tonumber(hxiclam.settings.session_skill_gain) or 0;
    if (profit ~= 0 or skill_gain > 0) then
        local history = hxiclam.settings.session_history;
        if (type(history) ~= 'table') then history = {}; end
        local _, skill_per_hour = session_skillups_per_hour();
        table.insert(history, 1, {
            profit = profit,
            gph = session_gil_per_hour(),
            skillups = tonumber(hxiclam.settings.session_skillups) or 0,
            skill_gain = skill_gain,
            skill_per_hour = skill_per_hour,
            ended = os.time()
        });
        local keep = math.max(1, tonumber(hxiclam.settings.prev_sessions_kept[1]) or 50);
        while (#history > keep) do table.remove(history); end
        hxiclam.settings.session_history = history;
    end

    hxiclam.settings.session_profit = 0;
    hxiclam.settings.session_skillups = 0;
    hxiclam.settings.session_skill_gain = 0;
    -- the gil/hour clock restarts on the next clamming action
    hxiclam.settings.session_start = 0;
end

local function clear_lifetime() hxiclam.settings.lifetime_profit = 0; end

-- Defined further down (needs the activity folder helpers). Writes the bucket contents to disk.
local save_bucket;

-- Capacity a new clamming kit starts with at a clamming skill (default: the current one).
-- Bucket Mastery raises it: 50 ponzes below skill 10, 100 from 10 (Recruit), 150 from 20
-- (Initiate), 200 from 30 (Novice). The skill has one decimal, so a small tolerance covers rounding (10.0 can be
-- stored as 9.9999...).
local function base_bucket_capacity(skill)
    skill = tonumber(skill or hxiclam.settings.clamming_skill) or 0;
    if (skill >= 29.95) then return 200; end
    if (skill >= 19.95) then return 150; end
    if (skill >= 9.95) then return 100; end
    return 50;
end

-- Raises the tracked capacity to the starting capacity, never lowers an upgraded bucket.
local function raise_bucket_capacity()
    hxiclam.settings.bucket_capacity = math.max(
                                           tonumber(hxiclam.settings.bucket_capacity) or 50,
                                           base_bucket_capacity());
end

local function clear_bucket()
    hxiclam.settings.bucket = {};
    hxiclam.settings.bucket_weight = 0;
    hxiclam.settings.bucket_capacity = base_bucket_capacity();
    if (save_bucket ~= nil) then save_bucket(); end
    -- note: this only clears the tracked stats. Whether a bucket is in use is tracked
    -- separately (set_bucket_active) since clearing stats doesn't change the kit you hold.
end

----------------------------------------------------------------------------------------------------
-- Activity file
-- Every dig / bucket event is appended to logs/activity/activity_<char>.log as:
--   <epoch seconds>|<YYYY-MM-DD HH:MM:SS>|<item or event>
-- The last line is read on load so the time of the last activity survives a reload or relog,
-- and the whole file is replayed by /hxiclam bucket rebuild.
----------------------------------------------------------------------------------------------------
local function activity_dir()
    return ('%s/addons/hxiclam/logs/activity/'):format(
               AshitaCore:GetInstallPath());
end

local function in_bibiki_bay()
    return AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0) == BIBIKI_BAY_ZONE_ID;
end

-- Shows or hides the window. Showing it outside Bibiki Bay overrides "Only Show In Bibiki Bay" until
-- it is hidden again, the character logs out or the addon is reloaded.
local function set_window_shown(shown)
    local s = hxiclam.settings;
    s.visible[1] = shown;
    hxiclam.last_attempt = ashita.time.clock()['ms']; -- restart the idle hide timer
    if (not shown) then
        hxiclam.force_show[1] = false;
    elseif (s.bibiki_only[1] and not in_bibiki_bay()) then
        hxiclam.force_show[1] = true;
    end
end

-- Sets logs.char_name to the character the loaded settings belong to, or nil when logged out.
-- The settings library knows the name before the party data does on login, and the party data can
-- still hold the previous character's name after a logout.
local function update_char_name()
    local name = nil;
    if (settings.logged_in == nil) then
        name = AshitaCore:GetMemoryManager():GetParty():GetMemberName(0);
    elseif (settings.logged_in) then
        name = settings.name;
    end
    if (name == '') then name = nil; end
    logs.char_name = name;
    return name;
end

local function activity_path()
    return ('%sactivity_%s.log'):format(activity_dir(),
                                        logs.char_name or 'unknown');
end

local function record_activity(label)
    local now = os.time();

    -- First clamming action of a session starts the gil/hour clock. Coming back from a pause moves
    -- the start forward by the idle time, so the break doesn't count once you clam again.
    local start = tonumber(hxiclam.settings.session_start) or 0;
    if (start == 0) then
        hxiclam.settings.session_start = now;
    else
        local idle_limit = idle_limit_seconds();
        local idle = now - math.max(start, hxiclam.last_activity);
        if (idle_limit ~= nil and idle > idle_limit) then
            hxiclam.settings.session_start = start + idle;
        end
    end
    hxiclam.last_activity = now;

    local dir = activity_dir();
    if (not ashita.fs.exists(dir)) then ashita.fs.create_dir(dir); end

    local file = io.open(activity_path(), 'a');
    if (file ~= nil) then
        file:write(('%d|%s|%s\n'):format(now,
                                         os.date('%Y-%m-%d %H:%M:%S', now),
                                         label));
        file:close();
    end
end

-- Returns the epoch of the newest line in the activity file, or 0 if there is none.
local function read_last_activity()
    local file = io.open(activity_path(), 'rb');
    if (file == nil) then return 0; end

    local size = file:seek('end');
    local start = math.max(0, size - 512);
    file:seek('set', start);
    local tail = file:read('*a') or '';
    file:close();

    -- the first line of the tail may be cut in half, so drop it
    if (start > 0) then
        local nl = tail:find('\n');
        tail = nl and tail:sub(nl + 1) or '';
    end

    local last = 0;
    for line in tail:gmatch('[^\r\n]+') do
        local epoch = tonumber(line:match('^(%d+)|'));
        if (epoch ~= nil) then last = epoch; end
    end
    return last;
end

----------------------------------------------------------------------------------------------------
-- Bucket in-use state, kept in its own text file so it survives reloads, relogs and crashes:
--   logs/activity/bucket_<char>.state  ->  <epoch>|<YYYY-MM-DD HH:MM:SS>|active  (or inactive)
----------------------------------------------------------------------------------------------------
local function bucket_state_path()
    return ('%sbucket_%s.state'):format(activity_dir(),
                                        logs.char_name or 'unknown');
end

local function set_bucket_active(active)
    hxiclam.settings.bucket_active = active;
    if (logs.char_name == nil) then return; end

    local dir = activity_dir();
    if (not ashita.fs.exists(dir)) then ashita.fs.create_dir(dir); end

    local file = io.open(bucket_state_path(), 'w');
    if (file ~= nil) then
        file:write(('%d|%s|%s\n'):format(os.time(),
                                         os.date('%Y-%m-%d %H:%M:%S'),
                                         active and 'active' or 'inactive'));
        file:close();
    end
end

-- The file wins over whatever the settings say. No file = this character never had a tracked kit,
-- so the bucket is only in use if there are items in it.
local function load_bucket_state()
    local file = io.open(bucket_state_path(), 'r');
    if (file == nil) then
        hxiclam.settings.bucket_active = next(hxiclam.settings.bucket) ~= nil;
        return;
    end
    local line = file:read('*l') or '';
    file:close();

    local state = line:match('^%d+|[^|]*|(%a+)');
    if (state == 'active') then
        hxiclam.settings.bucket_active = true;
    elseif (state == 'inactive') then
        hxiclam.settings.bucket_active = false;
    end
end

----------------------------------------------------------------------------------------------------
-- Bucket contents, kept in their own text file and rewritten after every change so a reload,
-- relog, game close or crash can't lose them (settings.save() only runs on unload):
--   logs/activity/bucketdata_<char>.txt  ->  #capacity|<n>  then one <item>|<count> line per item
-- #mastery marks files whose capacity already accounts for Bucket Mastery (see load_bucket_data).
----------------------------------------------------------------------------------------------------
local function bucket_data_path()
    return ('%sbucketdata_%s.txt'):format(activity_dir(),
                                          logs.char_name or 'unknown');
end

save_bucket = function()
    if (logs.char_name == nil) then return; end
    local dir = activity_dir();
    if (not ashita.fs.exists(dir)) then ashita.fs.create_dir(dir); end

    local file = io.open(bucket_data_path(), 'w');
    if (file == nil) then return; end
    file:write(('#capacity|%d\n'):format(
                   tonumber(hxiclam.settings.bucket_capacity) or 50));
    file:write('#mastery\n');
    for k, v in pairs(hxiclam.settings.bucket) do
        file:write(('%s|%d\n'):format(k, tonumber(v) or 0));
    end
    file:close();
end

-- The file wins over whatever the settings say. No file = leave the settings value alone.
local function load_bucket_data()
    local file = io.open(bucket_data_path(), 'r');
    if (file == nil) then
        -- No file yet (first run of this version): seed it from the bucket we already have
        -- so the next reload restores it.
        save_bucket();
        return;
    end

    local bucket = {};
    local capacity = nil;
    local mastery_known = false;
    local total = 0;
    for line in file:lines() do
        local cap = line:match('^#capacity|(%d+)');
        if (cap ~= nil) then
            capacity = tonumber(cap);
        elseif (line:match('^#mastery')) then
            mastery_known = true;
        else
            local name, count = line:match('^(.-)|(%d+)%s*$');
            if (name ~= nil and name ~= '') then
                bucket[name] = tonumber(count);
                total = total + tonumber(count);
            end
        end
    end
    file:close();

    hxiclam.settings.bucket = bucket;
    if (capacity ~= nil) then hxiclam.settings.bucket_capacity = capacity; end
    -- Files from older versions always started at 50, even with Bucket Mastery. Newer files are
    -- trusted as is: a bucket bought before skill 10, 20 or 30 keeps its size until the next kit.
    if (not mastery_known) then raise_bucket_capacity(); end
    update_weights(); -- recalculates bucket_weight from the restored items

    print(chat.header(addon.name):append(chat.message(
                                             ('Restored bucket from file: %d items, weight %s/%s.'):format(
                                                 total,
                                                 tostring(hxiclam.settings.bucket_weight),
                                                 tostring(hxiclam.settings.bucket_capacity)))));
end

-- Rebuilds the bucket from the activity log by replaying every dig since the last time a
-- bucket was obtained / turned in / lost. Returns the number of items, or nil if there is no log.
local function rebuild_bucket_from_log()
    local file = io.open(activity_path(), 'r');
    if (file == nil) then return nil; end

    local bucket = {};
    for line in file:lines() do
        local label = line:match('^%d+|[^|]*|(.*)$');
        if (label ~= nil) then
            label = (label:gsub('%s+$', ''));
            if (label == 'bucket obtained' or label == 'bucket turned in' or
                label == 'bucket lost') then
                bucket = {};
            else
                bucket[label] = (bucket[label] or 0) + 1;
            end
        end
    end
    file:close();

    local total = 0;
    for _, count in pairs(bucket) do total = total + count; end

    hxiclam.settings.bucket = bucket;
    update_weights();
    save_bucket();
    if (total > 0) then set_bucket_active(true); end
    return total;
end

----------------------------------------------------------------------------------------------------
-- Multi-character summary
-- Settings, the bucket and the activity files are already kept per character. On top of that each
-- character writes a one line summary into logs/activity/characters.txt so every character can see
-- the others (Characters tab / Characters section of the window):
--   <name>|<updated epoch>|<skill>|<lifetime>|<session>|<weight>|<capacity>|<bucket value>|<active 0/1>|<last activity>|<skill gained this session>
----------------------------------------------------------------------------------------------------
local function characters_path() return activity_dir() .. 'characters.txt'; end

local function read_characters()
    local list = {};
    local file = io.open(characters_path(), 'r');
    if (file == nil) then return list; end
    for line in file:lines() do
        local f = split(line, '|');
        if (f[1] ~= nil and f[1] ~= '') then
            table.insert(list, {
                name = f[1],
                updated = tonumber(f[2]) or 0,
                skill = tonumber(f[3]) or 0,
                lifetime = tonumber(f[4]) or 0,
                session = tonumber(f[5]) or 0,
                weight = tonumber(f[6]) or 0,
                capacity = tonumber(f[7]) or 0,
                value = tonumber(f[8]) or 0,
                active = f[9] == '1',
                last_activity = tonumber(f[10]) or 0,
                skillups = tonumber(f[11]) or 0
            });
        end
    end
    file:close();
    table.sort(list, function(a, b) return a.name < b.name; end);
    return list;
end

-- Rewrites this character's line (other characters' lines are kept as they are).
local function save_character_summary()
    local s = hxiclam.settings;
    local me = logs.char_name;
    if (me == nil or me == '') then return; end

    local value = 0;
    for k, v in pairs(s.bucket) do
        value = value + (tonumber(hxiclam.pricing[k]) or 0) * (tonumber(v) or 0);
    end

    local lines = {};
    local file = io.open(characters_path(), 'r');
    if (file ~= nil) then
        for line in file:lines() do
            local name = line:match('^([^|]+)|');
            if (name ~= nil and name ~= me) then table.insert(lines, line); end
        end
        file:close();
    end
    table.insert(lines, ('%s|%d|%s|%d|%d|%s|%s|%d|%d|%d|%.1f'):format(me,
                         os.time(), tostring(tonumber(s.clamming_skill) or 0),
                         tonumber(s.lifetime_profit) or 0,
                         tonumber(s.session_profit) or 0,
                         tostring(tonumber(s.bucket_weight) or 0),
                         tostring(tonumber(s.bucket_capacity) or 50), value,
                         (s.bucket_active or next(s.bucket) ~= nil) and 1 or 0,
                         tonumber(hxiclam.last_activity) or 0,
                         tonumber(s.session_skill_gain) or 0));

    local dir = activity_dir();
    if (not ashita.fs.exists(dir)) then ashita.fs.create_dir(dir); end
    local out = io.open(characters_path(), 'w');
    if (out == nil) then return; end
    out:write(table.concat(lines, '\n') .. '\n');
    out:close();
    hxiclam.characters = nil; -- read again next time it is shown
end

-- Fills in last found times that are still empty from the activity log.
local function backfill_last_found()
    local s = hxiclam.settings;
    local missing = {};
    for _, name in ipairs(s.rare_items) do
        if ((tonumber(s.last_found[name]) or 0) == 0) then table.insert(missing, name); end
    end
    if (#missing == 0) then return; end

    local file = io.open(activity_path(), 'r');
    if (file == nil) then return; end
    for line in file:lines() do
        local epoch, label = line:match('^(%d+)|[^|]*|(.-)%s*$');
        if (epoch ~= nil) then
            for _, name in ipairs(missing) do
                if (is_rare_item(label, name)) then s.last_found[name] = tonumber(epoch); end
            end
        end
    end
    file:close();
end

-- Cached list, re-read at most every 5 seconds.
local function get_characters()
    if (hxiclam.characters == nil or os.clock() - hxiclam.characters_read > 5) then
        hxiclam.characters = read_characters();
        hxiclam.characters_read = os.clock();
    end
    return hxiclam.characters;
end

----------------------------------------------------------------------------------------------------
-- Sounds with volume
-- ashita.misc.play_sound has no volume control, so for a volume below 100 the wav is copied once
-- with its samples scaled into <addon>/cache/<name>_<volume>_<size>.wav and that copy is played.
-- Supports 8/16/24/32 bit PCM and 32 bit float wav files (all the bundled tones).
----------------------------------------------------------------------------------------------------
local function read_u16(s, i) return s:byte(i) + s:byte(i + 1) * 256; end
local function read_u32(s, i)
    return s:byte(i) + s:byte(i + 1) * 256 + s:byte(i + 2) * 65536 +
               s:byte(i + 3) * 16777216;
end

-- Returns the wav content with every sample multiplied by scale, or nil if the format isn't known.
local function scale_wav(content, scale)
    if (#content < 44 or content:sub(1, 4) ~= 'RIFF' or content:sub(9, 12) ~=
        'WAVE') then return nil; end

    local fmt, bits, data_off, data_len = nil, nil, nil, nil;
    local pos = 13;
    while (pos + 8 <= #content) do
        local id = content:sub(pos, pos + 3);
        local size = read_u32(content, pos + 4);
        if (id == 'fmt ') then
            fmt = read_u16(content, pos + 8);
            bits = read_u16(content, pos + 22);
            -- WAVE_FORMAT_EXTENSIBLE: the real format is the start of the sub format GUID
            if (fmt == 0xFFFE and size >= 26) then
                fmt = read_u16(content, pos + 32);
            end
        elseif (id == 'data') then
            data_off = pos + 8 - 1; -- 0 based offset for ffi
            data_len = math.min(size, #content - data_off);
            break
        end
        pos = pos + 8 + size + (size % 2);
    end
    if (fmt == nil or data_off == nil) then return nil; end

    local buf = ffi.new('uint8_t[?]', #content);
    ffi.copy(buf, content, #content);
    local function clamp(v, lo, hi)
        if (v < lo) then return lo; end
        if (v > hi) then return hi; end
        return v;
    end

    if (fmt == 1 and bits == 16) then
        local p = ffi.cast('int16_t*', buf + data_off);
        for i = 0, math.floor(data_len / 2) - 1 do
            p[i] = clamp(math.floor(p[i] * scale), -32768, 32767);
        end
    elseif (fmt == 1 and bits == 8) then
        local p = buf + data_off;
        for i = 0, data_len - 1 do
            p[i] = clamp(math.floor((p[i] - 128) * scale) + 128, 0, 255);
        end
    elseif (fmt == 1 and bits == 24) then
        local p = buf + data_off;
        for i = 0, math.floor(data_len / 3) - 1 do
            local o = i * 3;
            local v = p[o] + p[o + 1] * 256 + p[o + 2] * 65536;
            if (v >= 8388608) then v = v - 16777216; end
            v = clamp(math.floor(v * scale), -8388608, 8388607);
            if (v < 0) then v = v + 16777216; end
            p[o] = v % 256;
            p[o + 1] = math.floor(v / 256) % 256;
            p[o + 2] = math.floor(v / 65536) % 256;
        end
    elseif (fmt == 1 and bits == 32) then
        local p = ffi.cast('int32_t*', buf + data_off);
        for i = 0, math.floor(data_len / 4) - 1 do
            p[i] = clamp(math.floor(p[i] * scale), -2147483648, 2147483647);
        end
    elseif (fmt == 3 and bits == 32) then
        local p = ffi.cast('float*', buf + data_off);
        for i = 0, math.floor(data_len / 4) - 1 do p[i] = p[i] * scale; end
    else
        return nil;
    end
    return ffi.string(buf, #content);
end

-- Plays tones/<name> at volume 0-100.
local function play_tone_file(name, volume)
    if (name == nil or name == '') then return; end
    volume = math.floor(tonumber(volume) or 100);
    if (volume <= 0) then return; end

    local path = ('%stones/%s'):format(addon.path, name);
    if (volume >= 100) then
        ashita.misc.play_sound(path);
        return;
    end

    local file = io.open(path, 'rb');
    if (file == nil) then return; end
    local content = file:read('*a') or '';
    file:close();

    local cache_dir = ('%scache/'):format(addon.path);
    local cache_path = ('%s%s_%d_%d.wav'):format(cache_dir,
                                                 (name:gsub('%.[Ww][Aa][Vv]$', '')),
                                                 volume, #content);
    if (not ashita.fs.exists(cache_path)) then
        local scaled = scale_wav(content, volume / 100.0);
        if (scaled == nil) then
            ashita.misc.play_sound(path); -- unknown format: play it as is
            return;
        end
        if (not ashita.fs.exists(cache_dir)) then
            ashita.fs.create_dir(cache_dir);
        end
        local out = io.open(cache_path, 'wb');
        if (out == nil) then
            ashita.misc.play_sound(path);
            return;
        end
        out:write(scaled);
        out:close();
    end
    ashita.misc.play_sound(cache_path);
end

-- Whole seconds since the last dig. A last dig in the future (the clock restarted since it was
-- saved) counts as long ago, so the timer can't get stuck.
local function dig_elapsed()
    local elapsed = ashita.time.clock()['s'] -
                        math.floor((tonumber(hxiclam.settings.last_dig) or 0) / 1000.0);
    if (elapsed < 0) then return DIG_SECONDS; end
    return elapsed;
end

-- Plays the dig ready sound once per dig (works even while the main window is hidden).
local function check_ready_sound()
    if (not hxiclam.play_tone or dig_elapsed() < DIG_SECONDS) then return; end
    hxiclam.play_tone = false;
    if (hxiclam.settings.enable_tone[1]) then
        play_tone_file(hxiclam.settings.tone, hxiclam.settings.tone_volume[1]);
    end
end

-- Sound picker used for both the dig ready and the turn in warning sounds.
-- Returns the new file name, or nil if nothing changed.
local function tone_combo(label, current)
    local picked = nil;
    if (imgui.BeginCombo(label, current or '')) then
        for _, v in ipairs(hxiclam.available_tones) do
            if (imgui.Selectable(v, v == current)) then picked = v; end
            if (v == current) then imgui.SetItemDefaultFocus(); end
        end
        imgui.EndCombo();
    end
    return picked;
end

----------------------------------------------------------------------------------------------------
-- Per item report
----------------------------------------------------------------------------------------------------
-- Returns shown_rows, hidden_count, total_item_stacks, total_count, total_weight, total_value.
-- Totals always cover the whole bucket, even for rows the filters hide.
local function item_rows()
    local s = hxiclam.settings;
    local all = {};
    local total_count, total_weight, total_value = 0, 0, 0;

    for name, count in pairs(s.bucket) do
        local c = tonumber(count) or 0;
        if (c > 0) then
            local price = tonumber(hxiclam.pricing[name]) or 0;
            local unit_weight = tonumber(hxiclam.weights[name]) or 0;
            table.insert(all, {
                name = name,
                count = c,
                price = price,
                unit_weight = unit_weight,
                weight = unit_weight * c,
                value = price * c
            });
            total_count = total_count + c;
            total_weight = total_weight + unit_weight * c;
            total_value = total_value + price * c;
        end
    end

    local keys = {'name', 'count', 'value', 'weight'};
    local key = keys[tonumber(s.items_sort_by) or 1] or 'name';
    local desc = s.items_sort_desc[1];
    table.sort(all, function(a, b)
        local x, y = a[key], b[key];
        if (x == y) then return a.name < b.name; end
        if (desc) then return x > y; end
        return x < y;
    end);

    local shown = {};
    local min_value = s.items_min_value[1];
    for _, row in ipairs(all) do
        local skip = false;
        if (s.items_hide_zero[1] and row.value <= 0) then skip = true; end
        if (min_value > 0 and row.value < min_value) then skip = true; end
        if (not skip) then table.insert(shown, row); end
    end

    local hidden = #all - #shown;
    local max_rows = s.items_max_rows[1];
    if (max_rows > 0) then
        while (#shown > max_rows) do
            table.remove(shown);
            hidden = hidden + 1;
        end
    end

    return shown, hidden, #all, total_count, total_weight, total_value;
end

----------------------------------------------------------------------------------------------------
-- "Consider turning in bucket" warning
----------------------------------------------------------------------------------------------------
-- True when the bucket weight has reached the color limit picked for the warning
-- (level 1 = warning/yellow limit, level 2 = critical/red limit).
local function turnin_warning_due()
    local s = hxiclam.settings;
    if (not s.turnin_warn[1]) then return false; end
    local weight = tonumber(s.bucket_weight) or 0;
    if (weight <= 0) then return false; end
    local left = (tonumber(s.bucket_capacity) or 50) - weight;
    if (tonumber(s.turnin_warn_level) == 1) then
        return left <= s.bucket_weight_warn_threshold[1];
    end
    return left <= s.bucket_weight_crit_threshold[1];
end

-- True when the tracked weight is over the bucket capacity (e.g. 62/50): the bucket broke.
local function bucket_over_capacity()
    local s = hxiclam.settings;
    if (not s.turnin_warn[1]) then return false; end
    return (tonumber(s.bucket_weight) or 0) > (tonumber(s.bucket_capacity) or 50);
end

-- Loads the current character's files on top of its settings. Called when the addon loads, on
-- login / logout / character switch and when the settings are reloaded or reset.
local function load_character()
    seed_lists();
    update_pricing();
    update_weights();
    migrate_last_found();
    hxiclam.rare_buf = nil;
    hxiclam.play_tone = false;
    hxiclam.flash_pending = false;
    hxiclam.flash_start = 0;
    hxiclam.share_status = nil;
    hxiclam.last_attempt = ashita.time.clock()['ms'];

    hxiclam.bucket_loaded_for = update_char_name();
    if (hxiclam.bucket_loaded_for == nil) then
        -- Logged out: these are the shared default settings, so they must not keep a bucket.
        hxiclam.last_activity = 0;
        hxiclam.settings.bucket = {};
        hxiclam.settings.bucket_weight = 0;
        hxiclam.settings.bucket_active = false;
        return;
    end

    -- Read first: a finished session's gil/hour stops at the last activity.
    hxiclam.last_activity = read_last_activity();
    backfill_last_found();
    if (hxiclam.reset_pending) then
        hxiclam.reset_pending = false;
        if (hxiclam.settings.reset_on_load[1]) then
            print(chat.header(addon.name):append(chat.message(
                                                     'Reset session on load (bucket kept).')));
            clear_session();
        end
    end

    load_bucket_state();
    load_bucket_data();
    hxiclam.turnin_warned = turnin_warning_due(); -- don't re-announce a bucket that was already full
    hxiclam.broken_warned = bucket_over_capacity();
    save_character_summary();
end

-- Called after each dig: prints / plays the warning once per bucket when the limit is reached.
-- Going over capacity replaces the "consider turning in" message with the bucket broken one.
local function check_turnin_warning()
    local s = hxiclam.settings;
    if (bucket_over_capacity()) then
        if (hxiclam.broken_warned) then return; end
        hxiclam.broken_warned = true;
        hxiclam.turnin_warned = true;
        if (s.turnin_warn_chat[1]) then
            print(chat.header(addon.name):append(chat.error(
                                                     ('Bucket at %s/%s pz. %s'):format(
                                                         tostring(s.bucket_weight),
                                                         tostring(s.bucket_capacity),
                                                         s.broken_warn_text[1]))));
        end
        if (s.turnin_warn_sound[1]) then
            play_tone_file(s.turnin_warn_tone, s.turnin_warn_volume[1]);
        end
        return;
    end
    hxiclam.broken_warned = false;
    if (not turnin_warning_due()) then
        hxiclam.turnin_warned = false;
        return;
    end
    if (hxiclam.turnin_warned) then return; end
    hxiclam.turnin_warned = true;

    if (s.turnin_warn_chat[1]) then
        print(chat.header(addon.name):append(chat.error(
                                                 ('Bucket at %s/%s pz, consider turning in bucket!'):format(
                                                     tostring(s.bucket_weight),
                                                     tostring(s.bucket_capacity)))));
    end
    if (s.turnin_warn_sound[1]) then
        play_tone_file(s.turnin_warn_tone, s.turnin_warn_volume[1]);
    end
end

----------------------------------------------------------------------------------------------------
-- Share: sends the chosen stats to chat channels (same idea as the infomanager addon)
----------------------------------------------------------------------------------------------------
-- {label, command, key}
local share_channels = {
    {'Say', '/s', 'say'}, {'Party', '/p', 'party'}, {'Linkshell', '/l', 'ls'},
    {'Linkshell2', '/l2', 'ls2'}, {'Shout', '/sh', 'shout'},
    {'Yell', '/yell', 'yell'}, {'Tell', '/t', 'tell'}
};

-- What can be shared: {setting key, label}
local share_fields = {
    {'share_bucket_weight', 'Bucket Weight'},
    {'share_bucket_value', 'Bucket Profit/Revenue'},
    {'share_bucket_items', 'Bucket Items'},
    {'share_session_profit', 'Session Profit'}, {'share_gph', 'Gil/Hour'},
    {'share_prev_session', 'Last Finished Session'},
    {'share_skill', 'Clamming Skill'}, {'share_skillups', 'Skill-Ups/Hour'},
    {'share_lifetime', 'Lifetime Profit'},
    {'share_last_found', 'Last Found Items'}
};

-- Longest single chat message we send. Longer shares are split into several messages.
local SHARE_MAX_LEN = 100;
-- Seconds between messages so the game doesn't drop the later ones.
local SHARE_GAP = 2;

-- Builds the list of "parts" of the share message from the ticked fields.
local function share_parts()
    local s = hxiclam.settings;
    local parts = {};
    local label = s.clamming.bucket_subtract[1] and 'Profit' or 'Revenue';

    if (s.share_bucket_weight[1]) then
        table.insert(parts, ('Bucket %s/%spz'):format(tostring(s.bucket_weight),
                                                      tostring(s.bucket_capacity)));
    end
    local _, _, _, _, _, total_value = item_rows();
    if (s.share_bucket_value[1]) then
        local v = total_value;
        if (s.clamming.bucket_subtract[1]) then
            v = v - s.clamming.bucket_cost[1];
        end
        table.insert(parts, ('Bucket %s %sg'):format(label:lower(), format_int(v)));
    end
    if (s.share_bucket_items[1]) then
        local all = {};
        for name, count in pairs(s.bucket) do
            if ((tonumber(count) or 0) > 0) then
                table.insert(all, ('%sx %s'):format(count, title_case(name)));
            end
        end
        table.sort(all);
        -- one part per item so a long bucket splits cleanly over several messages
        for i, text in ipairs(all) do
            table.insert(parts, (i == 1 and 'Items: ' or '') .. text);
        end
    end
    if (s.share_session_profit[1]) then
        table.insert(parts, ('Session %s %sg'):format(label:lower(),
                                                      format_int(s.session_profit)));
    end
    if (s.share_gph[1]) then
        local gph = session_gil_per_hour();
        if (gph ~= nil) then
            table.insert(parts, ('%sg/hr'):format(format_int(gph)));
        end
    end
    if (s.share_prev_session[1] and type(s.session_history) == 'table' and
        s.session_history[1] ~= nil) then
        table.insert(parts, ('Last session %sg'):format(format_int(
                                                            tonumber(s.session_history[1].profit) or 0)));
    end
    if (s.share_skill[1]) then
        table.insert(parts, ('Clamming skill %.1f (%s)'):format(
                         tonumber(s.clamming_skill) or 0,
                         skill_rank(s.clamming_skill)));
    end
    if (s.share_skillups[1]) then
        local _, gain_per_hour = session_skillups_per_hour();
        if (gain_per_hour ~= nil) then
            table.insert(parts, ('+%.1f skill/hr (+%.1f this session)'):format(
                             gain_per_hour, tonumber(s.session_skill_gain) or 0));
        end
    end
    if (s.share_lifetime[1]) then
        table.insert(parts, ('Lifetime %s %sg'):format(label:lower(),
                                                       format_int(s.lifetime_profit)));
    end
    if (s.share_last_found[1]) then
        for _, name in ipairs(s.rare_items) do
            local epoch = type(s.last_found) == 'table' and
                              tonumber(s.last_found[name]) or 0;
            if (epoch ~= nil and epoch > 0) then
                table.insert(parts, ('Last %s %s'):format(title_case(name),
                                                          os.date('%m/%d %H:%M', epoch)));
            end
        end
    end
    return parts;
end

-- Joins the parts with " | " into messages of at most SHARE_MAX_LEN characters.
local function share_messages()
    local parts = share_parts();
    local prefix = trim(hxiclam.settings.share_prefix[1] or '');
    local msgs = {};
    local current = prefix;
    for _, part in ipairs(parts) do
        -- < and > would be read by the game as chat tags like <me>
        part = part:gsub('[<>]', '');
        local fresh = current == prefix; -- nothing added to this message yet
        local candidate;
        if (current == '') then
            candidate = part;
        elseif (fresh) then
            candidate = current .. ' ' .. part;
        else
            candidate = current .. ' | ' .. part;
        end
        if (#candidate > SHARE_MAX_LEN and not fresh) then
            table.insert(msgs, current);
            current = prefix ~= '' and (prefix .. ' ' .. part) or part;
        else
            current = candidate;
        end
    end
    if (current ~= '' and current ~= prefix) then table.insert(msgs, current); end
    return msgs;
end

-- Sends the share to the given channel keys. tell_target is only used for 'tell'.
local function share_send(keys, tell_target)
    if (os.clock() < hxiclam.share_next) then
        hxiclam.share_status = 'Wait a moment before sharing again.';
        return;
    end
    local msgs = share_messages();
    if (#msgs == 0) then
        hxiclam.share_status = 'Nothing to share: tick at least one stat in the Share tab.';
        return;
    end

    local cmds, sent, tell_err = {}, {}, false;
    for _, c in ipairs(share_channels) do
        if (keys[c[3]]) then
            local prefix = c[2];
            if (c[3] == 'tell') then
                local who = (tell_target or ''):gsub('%s', '');
                if (who == '') then
                    tell_err = true;
                    prefix = nil;
                else
                    prefix = '/t ' .. who;
                    table.insert(sent, 'Tell ' .. who);
                end
            else
                table.insert(sent, c[1]);
            end
            if (prefix ~= nil) then
                for _, m in ipairs(msgs) do
                    table.insert(cmds, prefix .. ' ' .. m);
                end
            end
        end
    end

    if (#cmds == 0) then
        hxiclam.share_status = tell_err and 'Type a name to send the tell to.' or
                                   'Pick at least one channel.';
        return;
    end

    for i, cmd in ipairs(cmds) do
        if (i == 1) then
            AshitaCore:GetChatManager():QueueCommand(1, cmd);
        else
            (function() AshitaCore:GetChatManager():QueueCommand(1, cmd); end):once(
                (i - 1) * SHARE_GAP);
        end
    end
    hxiclam.share_next = os.clock() + (#cmds - 1) * SHARE_GAP + 3;
    hxiclam.share_status = ('Shared to %s at %s'):format(table.concat(sent, ', '),
                                                         os.date('%H:%M:%S'));
    if (tell_err) then
        hxiclam.share_status = hxiclam.share_status ..
                                   ' (no tell: type a name to send it to)';
    end
end

-- Sends to the channels ticked in the Share tab.
local function share_ticked()
    share_send(hxiclam.settings.share_channels,
               hxiclam.settings.share_tell_target[1]);
end

-- Screen flash: a full screen tinted window that fades out. Starts once the 10 second dig timer
-- after a dig has run out (works even while the main window is hidden).
local function render_flash()
    local s = hxiclam.settings;

    if (hxiclam.flash_pending and dig_elapsed() >= DIG_SECONDS) then
        hxiclam.flash_pending = false;
        if (s.flash_enabled[1]) then
            hxiclam.flash_start = ashita.time.clock()['ms'];
        end
    end

    if (hxiclam.flash_start == 0) then return; end
    if (not AshitaCore:GetFontManager():GetVisible()) then return; end

    local duration = math.max(50, s.flash_duration[1]);
    local pulses = math.max(1, s.flash_pulses[1]);
    local elapsed = ashita.time.clock()['ms'] - hxiclam.flash_start;
    if (elapsed >= duration * pulses) then
        hxiclam.flash_start = 0;
        return;
    end

    -- each pulse starts at full strength and fades out
    local fade = 1.0 - ((elapsed % duration) / duration);
    local color = s.flash_color;

    imgui.PushStyleColor(ImGuiCol_WindowBg, {color[1], color[2], color[3], 1.0});
    local vars = 0;
    if (ImGuiStyleVar_WindowRounding ~= nil) then
        imgui.PushStyleVar(ImGuiStyleVar_WindowRounding, 0.0);
        vars = vars + 1;
    end
    if (ImGuiStyleVar_WindowBorderSize ~= nil) then
        imgui.PushStyleVar(ImGuiStyleVar_WindowBorderSize, 0.0);
        vars = vars + 1;
    end

    imgui.SetNextWindowPos({0, 0}, ImGuiCond_Always);
    imgui.SetNextWindowSize({8192, 8192}, ImGuiCond_Always);
    imgui.SetNextWindowBgAlpha(s.flash_alpha[1] * color[4] * fade);
    imgui.Begin('HXIClam##Flash', true,
                bit.bor(ImGuiWindowFlags_NoDecoration, ImGuiWindowFlags_NoInputs,
                        ImGuiWindowFlags_NoMove,
                        ImGuiWindowFlags_NoSavedSettings,
                        ImGuiWindowFlags_NoFocusOnAppearing));
    imgui.End();

    if (vars > 0) then imgui.PopStyleVar(vars); end
    imgui.PopStyleColor(1);
end

local function item_name_text(name)
    local style = tonumber(hxiclam.settings.items_name_style) or 1;
    if (style == 2) then return name; end
    if (style == 3) then return name:upper(); end
    return title_case(name);
end

local function render_item_report()
    local s = hxiclam.settings;
    if (not s.items_enabled[1]) then return; end

    local shown, hidden, stacks, total_count, total_weight, total_value =
        item_rows();
    if (stacks == 0) then return; end -- nothing in the bucket, nothing to report

    imgui.Separator();
    if (s.items_collapsible[1]) then
        if (not imgui.CollapsingHeader('Bucket Items##items')) then return; end
    else
        imgui.Text('Bucket Items:');
    end

    for _, row in ipairs(shown) do
        local line = '';
        if (s.items_show_count[1]) then line = ('%sx '):format(row.count); end
        if (s.items_show_name[1]) then line = line .. item_name_text(row.name); end

        if (s.items_show_weight[1]) then
            local mode = tonumber(s.items_weight_mode) or 1;
            if (mode == 2) then
                line = line .. ('  %spz ea'):format(format_int(row.unit_weight));
            elseif (mode == 3) then
                line = line .. ('  %spz (%spz ea)'):format(
                           format_int(row.weight), format_int(row.unit_weight));
            else
                line = line .. ('  %spz'):format(format_int(row.weight));
            end
        end

        if (s.items_show_value[1]) then
            local mode = tonumber(s.items_value_mode) or 1;
            if (mode == 2) then
                line = line .. ('  @%sg ea'):format(format_int(row.price));
            elseif (mode == 3) then
                line = line .. ('  =%sg (%sg ea)'):format(format_int(row.value),
                                                         format_int(row.price));
            else
                line = line .. ('  =%sg'):format(format_int(row.value));
            end
        end
        line = trim(line);

        if (s.items_highlight[1] and row.value > 0 and row.value >=
            s.items_highlight_min[1]) then
            imgui.TextColored(s.item_highlight_color, line);
        else
            imgui.Text(line);
        end
    end

    if (hidden > 0) then imgui.Text(('(+%d hidden)'):format(hidden)); end

    if (s.items_show_totals[1]) then
        local line = 'Total:';
        if (s.items_show_count[1]) then
            line = line .. (' %s items'):format(format_int(total_count));
        end
        if (s.items_show_weight[1]) then
            line = line .. ('  %spz'):format(format_int(total_weight));
        end
        if (s.items_show_value[1]) then
            line = line .. ('  =%sg'):format(format_int(total_value));
        end
        imgui.Text(line);
    end
end

----------------------------------------------------------------------------------------------------
-- Settings editor
----------------------------------------------------------------------------------------------------
local function begin_tab_child(id, lines)
    imgui.BeginChild(id, {
        0, imgui.GetTextLineHeightWithSpacing() * (lines or MAX_HEIGHT_IN_LINES)
    }, ImGuiChildFlags_None, ImGuiWindowFlags_AlwaysAutoResize);
end

local function section(title)
    imgui.Separator();
    imgui.Text(title);
end

local function render_general_config()
    local s = hxiclam.settings;
    begin_tab_child('settings_general');

    imgui.Text('Window');
    if (imgui.Checkbox('Visible', s.visible)) then
        set_window_shown(s.visible[1]);
    end
    imgui.ShowHelp('Toggles if HXIClam is visible or not.');
    imgui.Checkbox('Only Show In Bibiki Bay', s.bibiki_only);
    imgui.ShowHelp(
        'Always shows the window in Bibiki Bay and hides it in every other zone. /hxiclam hide still closes it until you next enter the zone.');
    if (s.bibiki_only[1]) then
        if (imgui.Checkbox('Force Show In Every Zone', hxiclam.force_show) and
            hxiclam.force_show[1]) then
            s.visible[1] = true;
        end
        imgui.ShowHelp(
            'Shows the window outside Bibiki Bay too, until you untick this, use /hxiclam hide, log out or reload. /hxiclam show does the same.');
    end
    imgui.Checkbox('Lock Window Position', s.lock_window);
    imgui.ShowHelp('Stops the window from being dragged around.');
    imgui.InputInt('Hide After Idle Minutes', s.auto_hide_minutes);
    imgui.ShowHelp(
        'Hides the window after this many minutes without clamming. 0 = never hide. /hxiclam show brings it back. Not used while Only Show In Bibiki Bay is on.');
    imgui.SliderFloat('Opacity', s.opacity, 0.125, 1.0, '%.3f');
    imgui.ShowHelp('The opacity of the HXIClam window.');
    imgui.SliderFloat('Font Scale', s.font_scale, 0.1, 2.0, '%.3f');
    imgui.ShowHelp('The scaling of the font size.');
    imgui.SliderFloat('Weight Font Scale', s.bucket_weight_font_scale, 0.1, 2.0,
                      '%.3f');
    imgui.ShowHelp('The scaling of the font size for bucket weight.');

    section('Session');
    imgui.Checkbox('Reset Session On Load', s.reset_on_load);
    imgui.ShowHelp(
        'Resets the session profit every time the addon is loaded or reloaded. The bucket and lifetime profit are never reset by this.');
    imgui.Checkbox('Pause Gil/Hour When Idle', s.gph_pause_idle);
    imgui.ShowHelp(
        'Stops the gil/hour clock at your last clamming action once you have been idle longer than the minutes below, so AFK time does not drag the rate down. This does not reset anything.');
    imgui.InputInt('Pause Gil/Hour After Minutes', s.gph_pause_minutes);
    imgui.ShowHelp('Idle minutes before the gil/hour clock pauses.');
    imgui.Checkbox('Subtract Bucket Cost', s.clamming.bucket_subtract);
    imgui.ShowHelp(
        'Toggles if bucket costs are automatically subtracted from gil earned.');
    imgui.Checkbox('Enable Logging', s.enable_logging);
    imgui.ShowHelp(
        'Toggles whether drops and bucket turnins are logged in a text file.');

    section('Dig Timer');
    if (imgui.RadioButton('Dig Timer Count Up', s.dig_timer_countdown == false)) then
        s.dig_timer_countdown = false;
    end
    imgui.ShowHelp('Dig timer will count up to 9 and then display Dig Ready.');
    imgui.SameLine();
    if (imgui.RadioButton('Dig Timer Count Down', s.dig_timer_countdown == true)) then
        s.dig_timer_countdown = true;
    end
    imgui.ShowHelp(
        'Dig timer will count down from 10 and then display Dig Ready.');

    section('Sound');
    imgui.Checkbox('Enable sound', s.enable_tone);
    imgui.ShowHelp(
        'Enable/Disable a tone to be played when the dig timer is ready. It works even while the HXIClam window is hidden.');
    local picked_tone = tone_combo('Dig Ready Sound##tone', s.tone);
    if (picked_tone ~= nil) then s.tone = picked_tone; end
    imgui.ShowHelp(
        'The sound played when the dig timer is ready. Any .wav file you put in the hxiclam tones folder shows up here after pressing Refresh Sounds.');
    imgui.SameLine();
    if (imgui.ArrowButton('Tone_Test', ImGuiDir_Right)) then
        play_tone_file(s.tone, s.tone_volume[1]);
    end
    imgui.SliderInt('Dig Ready Volume', s.tone_volume, 0, 100, '%d%%');
    imgui.ShowHelp(
        'Volume of the dig ready sound (100 = the file as it is). Press the arrow to hear it.');
    if (imgui.Button('Refresh Sounds')) then update_tones(); end
    imgui.ShowHelp('Reads the tones folder again (after adding or removing .wav files).');

    section('Dig Ready Flash');
    imgui.Checkbox('Flash Screen When Ready', s.flash_enabled);
    imgui.ShowHelp(
        'Flashes the screen once the dig timer runs out and you can dig again. It works even while the HXIClam window is hidden.');
    imgui.ColorEdit4('Flash Color', s.flash_color);
    imgui.SliderFloat('Flash Opacity', s.flash_alpha, 0.05, 1.0, '%.2f');
    imgui.ShowHelp('How strong the flash is at its brightest.');
    imgui.InputInt('Flash Length (ms)', s.flash_duration);
    imgui.ShowHelp('How long one flash takes to fade out, in milliseconds.');
    imgui.InputInt('Flash Pulses', s.flash_pulses);
    imgui.ShowHelp('How many times it flashes in a row.');
    if (imgui.Button('Test Flash')) then
        hxiclam.flash_start = ashita.time.clock()['ms'];
    end

    section('Bucket Weight Colors');
    imgui.InputInt('Warning Weight Limit', s.bucket_weight_warn_threshold);
    imgui.ShowHelp(
        'How much weight left in your bucket will turn the bucket weight to the warning color.');
    imgui.InputInt('Critical Weight Limit', s.bucket_weight_crit_threshold);
    imgui.ShowHelp(
        'How much weight left in your bucket will turn the bucket weight to the critical color.');

    section('Fragile Bucket Warning');
    imgui.Checkbox('Warn On Fragile Bucket', s.bucket_break_warn);
    imgui.ShowHelp(
        'Shows a warning line in the window while you hold a bucket whose capacity is at least the value below (e.g. 200 ponze buckets break easily). Never shown once your clamming skill is 10 or higher.');
    imgui.InputInt('Warn At Capacity', s.bucket_break_capacity);
    imgui.ShowHelp('The bucket capacity (the number after the slash) that triggers the warning.');
    imgui.ColorEdit4('Warning Color', s.bucket_break_color);

    section('Turn In Bucket Warning');
    imgui.Checkbox('Warn To Turn In Bucket', s.turnin_warn);
    imgui.ShowHelp(
        'Shows "Consider turning in bucket!" in the window once the bucket weight turns the color picked below (e.g. red at 45/50 or 95/100 with the default limits).');
    local level_pick = combo_pick('Warn When Weight Turns##turnin_level',
                                  tonumber(s.turnin_warn_level) or 2, {
        'Warning Color (Warning Weight Limit)',
        'Critical Color (Critical Weight Limit)'
    });
    if (level_pick ~= nil) then s.turnin_warn_level = level_pick; end
    imgui.ShowHelp(
        'Which bucket weight color triggers the warning. The limits are set under Bucket Weight Colors above.');
    imgui.ColorEdit4('Turn In Warning Color', s.turnin_warn_color);
    imgui.Checkbox('Also Print In Chat', s.turnin_warn_chat);
    imgui.ShowHelp('Prints the warning in the chat log once per bucket.');
    imgui.Checkbox('Also Play A Sound', s.turnin_warn_sound);
    imgui.ShowHelp('Plays a sound once per bucket when the warning starts.');
    local picked_warn = tone_combo('Warning Sound##turnin_tone', s.turnin_warn_tone);
    if (picked_warn ~= nil) then s.turnin_warn_tone = picked_warn; end
    imgui.SameLine();
    if (imgui.ArrowButton('Turnin_Tone_Test', ImGuiDir_Right)) then
        play_tone_file(s.turnin_warn_tone, s.turnin_warn_volume[1]);
    end
    imgui.SliderInt('Warning Volume', s.turnin_warn_volume, 0, 100, '%d%%');
    imgui.InputText('Bucket Broken Message##broken_text', s.broken_warn_text, 96);
    imgui.ShowHelp(
        'Shown instead of "Consider turning in bucket!" when the weight goes over the capacity (e.g. 62/50), because the bucket broke. Also printed in chat when Also Print In Chat is on.');

    section('NPC Sell Prices');
    imgui.Checkbox('Track NPC Sell Prices', s.npc_price_track);
    imgui.ShowHelp(
        'When you pick an item to sell at an NPC vendor, the price the NPC pays for one is saved and the item\'s price in the Item Price tab is updated.');
    imgui.Checkbox('Only Items In The Price List', s.npc_price_only_listed);
    imgui.ShowHelp('Only updates items already in the Item Price list (the clamming items). Off = adds any item you sell.');
    imgui.Checkbox('Tell Me In Chat', s.npc_price_chat);
    imgui.ShowHelp('Prints a line in chat when an item price is updated from an NPC.');

    section('Bucket Total Colors');
    imgui.Checkbox('Enable Bucket Total Colors', s.enable_bucket_total_color);
    imgui.ShowHelp(
        'Enable or disable coloring of bucket profit/revenue based on gil values.');
    imgui.InputInt('Mid Value Bucket Threshold', s.mid_value_bucket_threshold);
    imgui.ShowHelp(
        'The profit/revenue threshold to color with the Mid Value color.');
    imgui.InputInt('High Value Bucket Threshold', s.high_value_bucket_threshold);
    imgui.ShowHelp(
        'The profit/revenue threshold to color with the High Value color.');

    imgui.EndChild();
end

-- The rows of the window that can be switched on/off: {setting key, label, help}
local display_toggles = {
    {'show_header', 'Header', 'The "Bucket Stats:" title.'},
    {'show_checkmark', 'Bucket Checkmark', 'Green when a bucket is in use, red when not.'},
    {'show_bucket_weight', 'Bucket Weight', 'Weight in the bucket / bucket capacity.'},
    {'show_dig_timer', 'Dig Timer', 'The dig timer (the ready sound still plays when hidden).'},
    {'show_bucket_profit', 'Bucket Profit', 'Profit (or revenue) of the current bucket.'},
    {'show_session_profit', 'Session Profit', 'Profit of the current session.'},
    {'show_gph', 'Gil/Hour', 'Gil per hour of the current session.'},
    {'show_reset_button', 'Reset Session Button', 'A button in the window that resets the session profit.'},
    {'show_prev_sessions', 'Previous Sessions', 'The list of finished sessions.'},
    {'show_skill', 'Clamming Skill', 'Your clamming skill (read from the skill-up chat message).'},
    {'show_skill_rank', 'Skill Rank Name', 'Shows the rank name (Amateur, Recruit...) after the skill.'},
    {'show_skillups_per_hour', 'Skill-Ups Per Hour', 'Average skill gained per hour (0.1 steps) and skill gained this session, under the clamming skill.'},
    {'show_settings_button', 'Settings Button', 'A Settings button in the window that opens this settings window (same as /hxiclam).'},
    {'show_rare_items', 'Last Found Items', 'The last found date/time rows for the tracked items.'},
    {'show_lifetime', 'Lifetime Profit', 'Lifetime profit (never resets unless you reset it).'},
    {'show_share_button', 'Share Button', 'A Share button in the window to send your stats to a chat channel.'},
    {'show_characters', 'Other Characters', 'A collapsible list of your other characters (skill, bucket, lifetime).'}
};

local function render_display_config()
    local s = hxiclam.settings;
    begin_tab_child('settings_display');

    imgui.Text('Window Rows');
    for _, t in ipairs(display_toggles) do
        imgui.Checkbox(t[2], s[t[1]]);
        imgui.ShowHelp(t[3]);
    end
    imgui.Checkbox('Confirm Before Reset', s.reset_confirm);
    imgui.ShowHelp(
        'The window reset button asks for a second click (within 3 seconds) so it is not pressed by accident.');

    section('Previous Sessions');
    imgui.Checkbox('Collapsible##prev_sessions', s.prev_sessions_collapsible);
    imgui.ShowHelp('Puts the previous sessions under a header you can click to open/close.');
    imgui.InputInt('Sessions Shown', s.prev_sessions_shown);
    imgui.ShowHelp('How many finished sessions to list in the window.');
    imgui.InputInt('Sessions Kept', s.prev_sessions_kept);
    imgui.ShowHelp('How many finished sessions are saved. Older ones are dropped when a new session ends.');
    if (s.prev_sessions_kept[1] < 1) then s.prev_sessions_kept[1] = 1; end
    imgui.Checkbox('Show Skill Gain##prev_skill', s.prev_sessions_skill);
    imgui.ShowHelp('Shows the skill gained per hour and in total (e.g. +0.6 skill/hr (+0.3)) on each session.');
    imgui.Checkbox('Remove Buttons In Window##prev_x', s.prev_sessions_remove_buttons);
    imgui.ShowHelp('Puts a small x button in front of each session in the window to remove it.');

    local history = s.session_history;
    if (type(history) == 'table' and #history > 0) then
        imgui.Text(('Saved sessions (%d):'):format(#history));
        imgui.SameLine();
        if (imgui.SmallButton('Remove All##prev_remove_all')) then
            s.session_history = {};
            history = {};
        end
        imgui.ShowHelp('Removes every saved previous session.');
        local remove_idx = nil;
        for i, entry in ipairs(history) do
            if (imgui.SmallButton('Remove##prev_cfg_remove_' .. i)) then
                remove_idx = i;
            end
            imgui.SameLine();
            local stamp = tonumber(entry.ended) ~= nil and
                              os.date('%m/%d %H:%M', entry.ended) or '--';
            imgui.Text(('%d. %sg  (%s)'):format(i, format_int(
                                                    tonumber(entry.profit) or 0),
                                                stamp));
        end
        if (remove_idx ~= nil) then table.remove(history, remove_idx); end
    else
        imgui.TextDisabled('No saved sessions.');
    end

    section('Last Found Items');
    imgui.Checkbox('Collapsible##rare_items', s.rare_collapsible);
    imgui.ShowHelp('Puts the last found items under a header you can click to open/close.');
    -- the editor keeps its own text buffer so a new empty line isn't swallowed while typing
    if (hxiclam.rare_buf == nil) then
        hxiclam.rare_buf = T {table.concat(s.rare_items, '\n')};
    end
    if (imgui.InputTextMultiline('##rare_items', hxiclam.rare_buf, 2048, {
        0, imgui.GetTextLineHeightWithSpacing() * 5
    })) then
        local list = {};
        for _, line in ipairs(split(hxiclam.rare_buf[1], '\n')) do
            local name = trim(line):lower();
            if (name ~= '') then table.insert(list, name); end
        end
        s.rare_items = list;
    end
    imgui.ShowHelp(
        'One item per line, lowercase item names exactly as they appear when found (e.g. tropical clam). Each one gets a row showing when it was last dug up.');

    local fmt_labels = {};
    for i, fmt in ipairs(time_formats) do fmt_labels[i] = os.date(fmt); end
    local picked = combo_pick('Time Format', tonumber(s.time_format_idx) or 1,
                              fmt_labels);
    if (picked ~= nil) then s.time_format_idx = picked; end
    imgui.Checkbox('Show How Long Ago', s.show_relative_time);
    imgui.ShowHelp('Adds e.g. (2h 15m ago) after the date/time.');

    imgui.EndChild();
end

local function render_items_config()
    local s = hxiclam.settings;
    begin_tab_child('settings_items');

    imgui.Text('Per Item Report');
    imgui.Checkbox('Show Item Report', s.items_enabled);
    imgui.ShowHelp(
        'Lists every item in the bucket. Turn this off to hide the whole report.');
    imgui.Checkbox('Collapsible', s.items_collapsible);
    imgui.ShowHelp('Puts the report under a header you can click to open/close.');

    section('Columns');
    imgui.Checkbox('Name', s.items_show_name);
    imgui.ShowHelp('The item name.');
    local name_pick = combo_pick('Name Style##name_style',
                                 tonumber(s.items_name_style) or 1,
                                 {'Title Case', 'lowercase', 'UPPERCASE'});
    if (name_pick ~= nil) then s.items_name_style = name_pick; end

    imgui.Checkbox('Count', s.items_show_count);
    imgui.ShowHelp('How many of the item you have (3x).');

    imgui.Checkbox('Weight', s.items_show_weight);
    imgui.ShowHelp('Weight in ponzes.');
    local weight_pick = combo_pick('Weight Shows##weight_mode',
                                   tonumber(s.items_weight_mode) or 1,
                                   {'Stack Total', 'Each', 'Both'});
    if (weight_pick ~= nil) then s.items_weight_mode = weight_pick; end

    imgui.Checkbox('Value', s.items_show_value);
    imgui.ShowHelp('Gil value.');
    local value_pick = combo_pick('Value Shows##value_mode',
                                  tonumber(s.items_value_mode) or 1,
                                  {'Stack Total', 'Price Each', 'Both'});
    if (value_pick ~= nil) then s.items_value_mode = value_pick; end
    imgui.ShowHelp(
        'The prices and weights come from the Item Price and Item Weight tabs.');

    imgui.Checkbox('Totals Line', s.items_show_totals);
    imgui.ShowHelp(
        'A line with the totals of the whole bucket (uses the Count/Weight/Value columns that are on).');

    section('Sorting');
    local picked = combo_pick('Sort By', tonumber(s.items_sort_by) or 1,
                              {'Name', 'Count', 'Value', 'Weight'});
    if (picked ~= nil) then s.items_sort_by = picked; end
    imgui.Checkbox('Descending', s.items_sort_desc);
    imgui.ShowHelp('Reverses the sort order (highest first).');

    section('Filters');
    imgui.Checkbox('Hide 0g Items', s.items_hide_zero);
    imgui.ShowHelp('Hides items that have no price set or are worth nothing.');
    imgui.InputInt('Hide Stacks Worth Less Than', s.items_min_value);
    imgui.ShowHelp(
        'Hides item stacks worth less than this many gil. 0 = hide nothing. The totals still count them.');
    imgui.InputInt('Max Rows', s.items_max_rows);
    imgui.ShowHelp('Only list this many items (after sorting). 0 = list all.');

    section('Highlight');
    imgui.Checkbox('Highlight Valuable Stacks', s.items_highlight);
    imgui.ShowHelp('Colors stacks worth at least the value below.');
    imgui.InputInt('Highlight At Value', s.items_highlight_min);
    imgui.ShowHelp('Minimum stack value in gil to highlight.');

    imgui.EndChild();
end

local function render_share_config()
    local s = hxiclam.settings;
    begin_tab_child('settings_share');

    imgui.Text('Channels');
    imgui.ShowHelp(
        'The Share button (and /hxiclam share) sends to every ticked channel, 2 seconds apart.');
    if (type(s.share_channels) ~= 'table') then s.share_channels = {}; end
    for i, c in ipairs(share_channels) do
        if (i > 1 and (i - 1) % 4 ~= 0) then imgui.SameLine(); end
        local v = {s.share_channels[c[3]] == true};
        if (imgui.Checkbox(c[1] .. '##share_ch_' .. c[3], v)) then
            s.share_channels[c[3]] = v[1];
        end
    end
    imgui.InputText('Tell Name##share_tell', s.share_tell_target, 32);
    imgui.ShowHelp('Who the tell goes to when Tell is ticked.');
    imgui.InputText('Message Prefix##share_prefix', s.share_prefix, 32);
    imgui.ShowHelp('Text put at the start of each message. Leave empty for none.');

    section('What To Share');
    for i, f in ipairs(share_fields) do
        if (i % 2 == 0) then imgui.SameLine(220); end
        imgui.Checkbox(f[2] .. '##' .. f[1], s[f[1]]);
    end

    section('Preview');
    local msgs = share_messages();
    if (#msgs == 0) then
        imgui.TextDisabled('(nothing ticked to share)');
    else
        for _, m in ipairs(msgs) do imgui.TextWrapped(m); end
    end

    imgui.Spacing();
    if (imgui.Button('Share Now')) then share_ticked(); end
    if (hxiclam.share_status ~= nil) then
        imgui.SameLine();
        imgui.TextDisabled(hxiclam.share_status);
    end

    imgui.EndChild();
end

local function render_characters_config()
    begin_tab_child('settings_characters');

    imgui.Text('Characters');
    imgui.ShowHelp(
        'Settings, buckets and logs are saved per character automatically. Each character also saves a summary here when it clams, so you can see all of them from any character.');
    local list = get_characters();
    if (#list == 0) then
        imgui.TextDisabled('No characters saved yet. Each character shows up after it clams once.');
    else
        local cols = {0, 110, 210, 300, 400};
        local headers = {'Name', 'Skill', 'Bucket', 'Lifetime', 'Last Active'};
        for i, h in ipairs(headers) do
            if (i > 1) then imgui.SameLine(cols[i]); end
            imgui.Text(h);
        end
        imgui.Separator();
        local total = 0;
        for _, c in ipairs(list) do
            local mine = c.name == logs.char_name;
            local cells = {
                c.name .. (mine and ' *' or ''), ('%.1f'):format(c.skill),
                c.active and ('%s/%s'):format(tostring(c.weight), tostring(c.capacity)) or '--',
                format_int(c.lifetime) .. 'g',
                c.last_activity > 0 and format_ago(os.time() - c.last_activity) or '--'
            };
            for i, text in ipairs(cells) do
                if (i > 1) then imgui.SameLine(cols[i]); end
                imgui.Text(tostring(text));
            end
            total = total + c.lifetime;
        end
        imgui.Separator();
        imgui.Text('All characters lifetime: ' .. format_int(total) .. 'g');
        imgui.TextDisabled('* = the character you are on');
    end

    imgui.EndChild();
end

local function render_theme_config()
    local s = hxiclam.settings;
    begin_tab_child('settings_theme');

    imgui.Text('Theme: ' .. tostring(s.theme_name));
    imgui.Checkbox('Use Theme Colors', s.use_theme);
    imgui.ShowHelp(
        'Off = the window uses the default ImGui colors for background, text, border and separators.');
    imgui.Checkbox('Apply To Editor', s.theme_editor);
    imgui.ShowHelp('Also uses the theme for this settings window.');

    section('Presets');
    local picked = combo_pick('##theme_preset', hxiclam.theme_pick, theme_names);
    if (picked ~= nil) then hxiclam.theme_pick = picked; end
    imgui.SameLine();
    if (imgui.Button('Apply Preset')) then
        apply_theme(theme_names[hxiclam.theme_pick]);
    end
    imgui.ShowHelp(
        'Copies the preset colors into the color settings below. You can tweak them afterwards.');

    section('Window');
    imgui.SliderFloat('Corner Rounding', s.window_rounding, 0.0, 12.0, '%.1f');
    imgui.Checkbox('Window Border', s.window_border);

    section('Colors');
    local function color(label, key, help)
        if (imgui.ColorEdit4(label, s[key])) then s.theme_name = 'Custom'; end
        imgui.ShowHelp(help);
    end
    color('Window Background', 'window_bg_color',
          'Background color (the opacity slider in General still controls its transparency).');
    color('Text', 'text_color', 'Main text color.');
    color('Border', 'border_color', 'Window border color (needs Window Border on).');
    color('Separator', 'separator_color', 'Color of the lines between sections.');
    color('Checkmark In Use', 'check_on_color', 'Checkmark color while a bucket is in use.');
    color('Checkmark Not In Use', 'check_off_color', 'Checkmark color while no bucket is in use.');
    color('Warning Bucket', 'bucket_weight_warn_color', 'Bucket weight at the warning limit.');
    color('Critical Bucket', 'bucket_weight_crit_color', 'Bucket weight at the critical limit.');
    color('Dig Timer Ready', 'dig_timer_ready_color', 'The color of Dig Ready.');
    color('Negative Value', 'negative_value_bucket_color', 'Profit at or below 0.');
    color('Mid Value', 'mid_value_bucket_color', 'Profit at or above the mid threshold.');
    color('High Value', 'high_value_bucket_color', 'Profit at or above the high threshold.');
    color('Item Highlight', 'item_highlight_color', 'Highlighted valuable item stacks.');

    imgui.EndChild();
end

----------------------------------------------------------------------------------------------------
-- Item price / weight list editor
-- Both lists are still stored as "itemname:value" lines in the settings (same format as before,
-- so existing settings files keep working). The editor parses them into entries each frame,
-- changes the entries, and writes the whole list back sorted by name.
----------------------------------------------------------------------------------------------------
local list_editors = {
    price = {
        key = 'item_index',
        defaults = data.ItemIndex,
        label = 'Price',
        unit = 'g',
        other = 'weight',
        default_step_idx = 5, -- 100
        apply = update_pricing
    },
    weight = {
        key = 'item_weight_index',
        defaults = data.ItemWeightIndex,
        label = 'Weight',
        unit = 'pz',
        other = 'price',
        default_step_idx = 1, -- 1
        apply = update_weights
    }
};

local step_options = {1, 5, 10, 50, 100, 500, 1000};
local step_labels = {'1', '5', '10', '50', '100', '500', '1000'};
local sort_options = {
    'Name (A-Z)', 'Name (Z-A)', 'Value (Low-High)', 'Value (High-Low)'
};
local bulk_options = {
    'Set To', 'Add', 'Subtract', 'Increase By %', 'Decrease By %'
};

local list_states = {};
local function list_state(id)
    local st = list_states[id];
    if (st == nil) then
        st = {
            filter = T {''},
            new_name = T {''},
            new_value = T {0},
            raw = T {false}, -- raw text mode (the old multiline editor)
            raw_buf = nil,
            step_idx = list_editors[id].default_step_idx,
            sort_idx = 1,
            bulk_idx = 1,
            bulk_amount = T {0},
            selected = {}, -- item name -> true
            confirm_until = 0, -- clock ms until which "Remove Selected" asks to confirm
            message = '',
            message_until = 0
        };
        list_states[id] = st;
    end
    return st;
end

local function say(st, text)
    st.message = text;
    st.message_until = ashita.time.clock()['ms'] + 4000;
end

local function round(v) return math.floor(v + 0.5); end

local function num_text(v)
    v = tonumber(v) or 0;
    if (v == math.floor(v)) then return ('%d'):format(v); end
    return tostring(v);
end

-- {"tropical clam:5000", ...} -> {{name = 'tropical clam', value = 5000}, ...}
-- A line without a number gets the value 0. Duplicate names keep the last value.
local function parse_entries(list)
    local entries, index = {}, {};
    for _, line in ipairs(list or {}) do
        local name, rest = tostring(line):match('^(.-):(.*)$');
        if (name == nil) then name, rest = tostring(line), '0'; end
        name = trim(name):lower();
        local value = tonumber(trim(rest)) or 0;
        if (name ~= '') then
            if (index[name] ~= nil) then
                entries[index[name]].value = value;
            else
                table.insert(entries, {name = name, value = value});
                index[name] = #entries;
            end
        end
    end
    return entries;
end

-- Writes the entries back to the settings (sorted by name) and refreshes the lookup tables.
local function commit_entries(cfg, entries)
    table.sort(entries, function(a, b) return a.name < b.name; end);
    local list = {};
    for _, e in ipairs(entries) do
        table.insert(list, e.name .. ':' .. num_text(e.value));
    end
    hxiclam.settings[cfg.key] = list;
    cfg.apply();
end

local function entry_matches(e, filter)
    filter = trim(filter or ''):lower();
    return filter == '' or e.name:find(filter, 1, true) ~= nil;
end

local function apply_bulk(value, mode, amount)
    if (mode == 2) then return value + amount; end
    if (mode == 3) then return value - amount; end
    if (mode == 4) then return value * (1 + amount / 100); end
    if (mode == 5) then return value * (1 - amount / 100); end
    return amount;
end

local function render_list_editor(id)
    local cfg = list_editors[id];
    local other = list_editors[cfg.other];
    local st = list_state(id);
    local s = hxiclam.settings;
    local now = ashita.time.clock()['ms'];

    local entries = parse_entries(s[cfg.key]);
    local have = {};
    for _, e in ipairs(entries) do have[e.name] = true; end

    -- Raw text mode: the plain "itemname:value" text box for bulk pasting / editing.
    if (imgui.Checkbox('Raw Text Mode##raw_' .. id, st.raw)) then
        st.raw_buf = nil;
    end
    imgui.ShowHelp(
        'Edit the whole list as plain text, one itemname:value per line (for pasting a list in). Changes apply as you type.');
    if (st.raw[1]) then
        if (st.raw_buf == nil) then
            st.raw_buf = T {table.concat(s[cfg.key], '\n')};
        end
        if (imgui.InputTextMultiline('##raw_text_' .. id, st.raw_buf, 8192, {
            0, imgui.GetTextLineHeightWithSpacing() * (MAX_HEIGHT_IN_LINES - 4)
        })) then
            s[cfg.key] = split(st.raw_buf[1], '\n');
            cfg.apply();
        end
        return;
    end

    imgui.SameLine();
    imgui.Text(('%d items'):format(#entries));
    imgui.SameLine();
    if (imgui.Button('Add Missing Defaults##defaults_' .. id)) then
        local added = 0;
        for _, d in ipairs(parse_entries(cfg.defaults)) do
            if (not have[d.name]) then
                table.insert(entries, d);
                have[d.name] = true;
                added = added + 1;
            end
        end
        if (added > 0) then commit_entries(cfg, entries); end
        say(st, ('Added %d missing default item(s).'):format(added));
    end
    imgui.ShowHelp(
        'Adds every item from the built-in default list that is not in your list yet. Items you already have are not changed.');

    -- Filter / sort / step
    imgui.PushItemWidth(180);
    imgui.InputText('Filter##filter_' .. id, st.filter, 64);
    imgui.PopItemWidth();
    imgui.ShowHelp('Only lists items whose name contains this text.');

    imgui.PushItemWidth(180);
    local sort_pick = combo_pick('Sort##sort_' .. id, st.sort_idx, sort_options);
    imgui.PopItemWidth();
    if (sort_pick ~= nil) then st.sort_idx = sort_pick; end
    imgui.SameLine();
    imgui.PushItemWidth(80);
    local step_pick = combo_pick('+/- Step##step_' .. id, st.step_idx,
                                 step_labels);
    imgui.PopItemWidth();
    if (step_pick ~= nil) then st.step_idx = step_pick; end
    imgui.ShowHelp('How much the + and - buttons on each row change the value.');
    local step = step_options[st.step_idx] or 1;

    -- Add / update one item
    section('Add Item');
    imgui.PushItemWidth(180);
    imgui.InputText('Name##new_name_' .. id, st.new_name, 64);
    imgui.PopItemWidth();
    imgui.ShowHelp('Lowercase item name exactly as it appears when found.');
    imgui.PushItemWidth(120);
    imgui.InputInt(cfg.label .. '##new_value_' .. id, st.new_value);
    imgui.PopItemWidth();
    imgui.SameLine();
    if (imgui.Button('Add / Update##add_' .. id)) then
        local name = trim(st.new_name[1]):lower();
        if (name == '') then
            say(st, 'Type an item name first.');
        else
            local value = math.max(0, st.new_value[1]);
            local found = false;
            for _, e in ipairs(entries) do
                if (e.name == name) then
                    e.value = value;
                    found = true;
                end
            end
            if (not found) then
                table.insert(entries, {name = name, value = value});
            end
            commit_entries(cfg, entries);
            st.new_name[1] = '';
            say(st, ('%s %s.'):format(found and 'Updated' or 'Added', name));
        end
    end
    imgui.ShowHelp(
        'Adds the item, or changes its value if it is already in the list.');

    -- Dropdown of items that are in the other list but not in this one
    local missing = {};
    for _, e in ipairs(parse_entries(s[other.key])) do
        if (not have[e.name]) then table.insert(missing, e.name); end
    end
    table.sort(missing);
    imgui.PushItemWidth(240);
    if (imgui.BeginCombo('Add From ' .. other.label .. ' List##other_' .. id,
                         ('%d not in this list'):format(#missing))) then
        for i, name in ipairs(missing) do
            if (imgui.Selectable(name .. '##missing_' .. i)) then
                table.insert(entries, {name = name, value = 0});
                commit_entries(cfg, entries);
                say(st, ('Added %s with a value of 0.'):format(name));
                break;
            end
        end
        imgui.EndCombo();
    end
    imgui.PopItemWidth();
    imgui.ShowHelp(
        'Lists items that have a ' .. other.label:lower() ..
            ' but no ' .. cfg.label:lower() ..
            ' yet. Picking one adds it with a value of 0 that you can then change.');

    -- Selected items: remove / bulk change
    section('Selected Items');
    local sel_count = 0;
    for _, e in ipairs(entries) do
        if (st.selected[e.name]) then sel_count = sel_count + 1; end
    end

    if (imgui.Button('Select All Shown##selall_' .. id)) then
        for _, e in ipairs(entries) do
            if (entry_matches(e, st.filter[1])) then
                st.selected[e.name] = true;
            end
        end
    end
    imgui.SameLine();
    if (imgui.Button('Select None##selnone_' .. id)) then st.selected = {}; end
    imgui.SameLine();
    local confirming = now < st.confirm_until;
    local remove_label = confirming and
                             ('Click Again To Remove %d'):format(sel_count) or
                             ('Remove Selected (%d)'):format(sel_count);
    if (imgui.Button(remove_label .. '###remove_' .. id)) then
        if (sel_count == 0) then
            say(st, 'Nothing selected.');
        elseif (not confirming) then
            st.confirm_until = now + 3000;
        else
            local kept = {};
            for _, e in ipairs(entries) do
                if (not st.selected[e.name]) then table.insert(kept, e); end
            end
            commit_entries(cfg, kept);
            entries = kept;
            st.selected = {};
            st.confirm_until = 0;
            say(st, ('Removed %d item(s).'):format(sel_count));
            sel_count = 0;
        end
    end
    imgui.ShowHelp(
        'Removes the checked items from the list. Asks for a second click within 3 seconds.');

    imgui.PushItemWidth(150);
    local bulk_pick = combo_pick('##bulk_' .. id, st.bulk_idx, bulk_options);
    imgui.PopItemWidth();
    if (bulk_pick ~= nil) then st.bulk_idx = bulk_pick; end
    imgui.SameLine();
    imgui.PushItemWidth(120);
    imgui.InputInt('##bulk_amount_' .. id, st.bulk_amount);
    imgui.PopItemWidth();
    imgui.SameLine();
    if (imgui.Button(('Apply To %d Selected###bulk_apply_' .. id):format(
                         sel_count))) then
        if (sel_count == 0) then
            say(st, 'Nothing selected.');
        else
            for _, e in ipairs(entries) do
                if (st.selected[e.name]) then
                    e.value = math.max(0, round(
                                           apply_bulk(e.value, st.bulk_idx,
                                                      st.bulk_amount[1])));
                end
            end
            commit_entries(cfg, entries);
            say(st, ('Changed %d item(s).'):format(sel_count));
        end
    end
    imgui.ShowHelp(
        'Changes every checked item at once: set to a value, add/subtract an amount, or raise/lower by a percentage. Values never go below 0.');

    -- The list
    section('Items');
    local view = {};
    for _, e in ipairs(entries) do
        if (entry_matches(e, st.filter[1])) then table.insert(view, e); end
    end
    table.sort(view, function(a, b)
        if (st.sort_idx == 2) then
            return a.name > b.name;
        elseif (st.sort_idx == 3) then
            if (a.value == b.value) then return a.name < b.name; end
            return a.value < b.value;
        elseif (st.sort_idx == 4) then
            if (a.value == b.value) then return a.name < b.name; end
            return a.value > b.value;
        end
        return a.name < b.name;
    end);
    imgui.Text(('Showing %d of %d'):format(#view, #entries));

    imgui.BeginChild('list_' .. id, {
        0, imgui.GetTextLineHeightWithSpacing() * 11
    }, ImGuiChildFlags_None, 0);

    local changed = false;
    local remove_name = nil;
    for _, e in ipairs(view) do
        imgui.PushID(id .. ':' .. e.name);

        local checked = T {st.selected[e.name] == true};
        if (imgui.Checkbox('##sel', checked)) then
            st.selected[e.name] = checked[1] or nil;
        end
        imgui.SameLine();
        imgui.Text(e.name);
        imgui.SameLine(240);

        if (imgui.Button(' - ##dec')) then
            e.value = math.max(0, e.value - step);
            changed = true;
        end
        imgui.SameLine();
        imgui.PushItemWidth(90);
        local typed = T {math.floor(e.value)};
        if (imgui.InputInt('##value', typed, 0, 0)) then
            e.value = math.max(0, typed[1]);
            changed = true;
        end
        imgui.PopItemWidth();
        imgui.SameLine();
        if (imgui.Button(' + ##inc')) then
            e.value = e.value + step;
            changed = true;
        end
        imgui.SameLine();
        imgui.Text(cfg.unit);
        imgui.SameLine();
        if (imgui.Button(' X ##del')) then remove_name = e.name; end

        imgui.PopID();
    end
    if (#view == 0) then imgui.Text('No matching items.'); end
    imgui.EndChild();

    if (remove_name ~= nil) then
        local kept = {};
        for _, e in ipairs(entries) do
            if (e.name ~= remove_name) then table.insert(kept, e); end
        end
        st.selected[remove_name] = nil;
        commit_entries(cfg, kept);
        say(st, ('Removed %s.'):format(remove_name));
    elseif (changed) then
        commit_entries(cfg, entries);
    end

    if (st.message ~= '' and now < st.message_until) then
        imgui.TextColored({1.0, 1.0, 0.4, 1.0}, st.message);
    end
end

local function render_item_price_config()
    begin_tab_child('settings_prices', MAX_HEIGHT_IN_LINES + 6);

    imgui.Text('Item Prices');
    imgui.InputInt('Bucket Cost', hxiclam.settings.clamming.bucket_cost);
    imgui.ShowHelp('Cost of a single bucket.');
    imgui.Separator();

    render_list_editor('price');
    imgui.EndChild();
end

local function render_item_weight_config()
    begin_tab_child('settings_weights', MAX_HEIGHT_IN_LINES + 6);

    imgui.Text('Item Weights');
    render_list_editor('weight');
    imgui.EndChild();
end

local function render_editor()
    if (not hxiclam.editor.is_open[1]) then return; end

    local colors, vars = push_theme(true);
    imgui.SetNextWindowSize({0, 0}, ImGuiCond_Always);
    if (imgui.Begin('HXIClam##Config', hxiclam.editor.is_open,
                    ImGuiWindowFlags_AlwaysAutoResize)) then

        if (imgui.Button('Save Settings')) then
            settings.save();
            print(
                chat.header(addon.name):append(chat.message('Settings saved.')));
        end
        imgui.SameLine();
        if (imgui.Button('Reload Settings')) then
            settings.reload();
            print(chat.header(addon.name):append(chat.message(
                                                     'Settings reloaded.')));
        end
        imgui.SameLine();
        if (imgui.Button('Reset Settings')) then
            -- keep lifetime profit, session history, skill and last found times across a reset
            local lifetime = hxiclam.settings.lifetime_profit;
            local history = hxiclam.settings.session_history;
            local skill = hxiclam.settings.clamming_skill;
            local last_found = hxiclam.settings.last_found;
            settings.reset();
            hxiclam.settings.lifetime_profit = lifetime;
            hxiclam.settings.session_history = history;
            hxiclam.settings.clamming_skill = skill;
            raise_bucket_capacity();
            hxiclam.settings.last_found = last_found;
            save_character_summary();
            settings.save();
            print(chat.header(addon.name):append(chat.message(
                                                     'Settings reset to defaults.')));
        end
        imgui.SameLine();
        if (imgui.Button('Update Pricing')) then
            update_pricing();
            print(chat.header(addon.name):append(
                      chat.message('Pricing updated.')));
        end
        imgui.SameLine();
        if (imgui.Button('Update Weights')) then
            update_weights();
            print(chat.header(addon.name):append(
                      chat.message('Weights updated.')));
        end
        if (imgui.Button('Reset Session')) then
            clear_session();
            print(chat.header(addon.name):append(chat.message(
                                                     'Reset session profit.')));
        end
        imgui.SameLine();
        if (imgui.Button('Clear Bucket')) then
            clear_bucket();
            print(
                chat.header(addon.name):append(chat.message('Cleared bucket.')));
        end
        imgui.SameLine();
        if (imgui.Button('Rebuild Bucket')) then
            local total = rebuild_bucket_from_log();
            print(chat.header(addon.name):append(chat.message(
                                                     total == nil and
                                                         'No activity log found to rebuild the bucket from.' or
                                                         ('Rebuilt bucket from activity log: %d items.'):format(
                                                             total))));
        end
        imgui.SameLine();
        if (imgui.Button('Clear All')) then
            clear_session();
            clear_bucket();
            print(chat.header(addon.name):append(chat.message(
                                                     'Cleared bucket and reset session profit.')));
        end
        imgui.SameLine();
        if (imgui.Button('Reset Lifetime')) then
            clear_lifetime();
            print(chat.header(addon.name):append(chat.message(
                                                     'Reset lifetime profit.')));
        end

        imgui.Separator();

        if (imgui.BeginTabBar('##hxiclam_tabbar',
                              ImGuiTabBarFlags_NoCloseWithMiddleMouseButton)) then
            if (imgui.BeginTabItem('General', nil, 0)) then
                render_general_config();
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Display', nil, 0)) then
                render_display_config();
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Items', nil, 0)) then
                render_items_config();
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Share', nil, 0)) then
                render_share_config();
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Characters', nil, 0)) then
                render_characters_config();
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Theme', nil, 0)) then
                render_theme_config();
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Item Price', nil, 0)) then
                render_item_price_config();
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Item Weight', nil, 0)) then
                render_item_weight_config();
                imgui.EndTabItem();
            end
            imgui.EndTabBar();
        end

    end
    imgui.End();
    pop_theme(colors, vars);
end

--[[
* Registers a callback for the settings to monitor for character switches.
--]]
settings.register('settings', 'settings_update', function(s)
    if (s ~= nil) then hxiclam.settings = s; end

    -- raw text boxes still hold the previous list
    for _, st in pairs(list_states) do st.raw_buf = nil; end

    load_character();
    settings.save();
end);

--[[
* event: load
* desc : Event called when the addon is being loaded.
--]]
ashita.events.register('load', 'load_cb', function()
    update_tones();
    -- Only the session profit is reset on load, the bucket is kept. When the addon is loaded
    -- before logging in, the reset happens once the character is known.
    hxiclam.reset_pending = true;
    load_character();
end);

--[[
* event: unload
* desc : Event called when the addon is being unloaded.
--]]
ashita.events.register('unload', 'unload_cb', function()
    -- Write the bucket contents first so the file always matches what was on screen.
    -- (Skipped if the bucket was never loaded, so an empty bucket can't overwrite the file.)
    if (hxiclam.bucket_loaded_for ~= nil) then
        save_bucket();
        save_character_summary();
    end
    -- Save the current settings..
    settings.save();
end);

--[[
* event: command
* desc : Event called when the addon is processing a command.
--]]
ashita.events.register('command', 'command_cb', function(e)
    -- Parse the command arguments..
    local args = e.command:args();
    if (#args == 0 or not args[1]:any('/hxiclam')) then return; end

    -- Block all related commands..
    e.blocked = true;

    -- Handle: /hxiclam - Toggles the hxiclam editor.
    -- Handle: /hxiclam edit - Toggles the hxiclam editor.
    if (#args == 1 or (#args >= 2 and args[2]:any('edit'))) then
        hxiclam.editor.is_open[1] = not hxiclam.editor.is_open[1];
        return;
    end

    -- Handle: /hxiclam help - Lists the commands.
    if (#args >= 2 and args[2]:any('help')) then
        print_help(false);
        return;
    end

    -- Handle: /hxiclam debug - Toggles mode debug output while testing chat filters.
    if (#args >= 2 and args[2]:any('debug')) then
        hxiclam.debug_mode = not hxiclam.debug_mode;
        hxiclam.debug_count = 0;
        print(chat.header(addon.name):append(chat.message(
                                                 hxiclam.debug_mode and
                                                     'Debug mode enabled.' or
                                                     'Debug mode disabled.')));
        return;
    end

    -- Handle: /hxiclam save - Saves the current settings.
    if (#args >= 2 and args[2]:any('save')) then
        update_pricing();
        update_weights();
        settings.save();
        print(chat.header(addon.name):append(chat.message('Settings saved.')));
        return;
    end

    -- Handle: /hxiclam reload - Reloads the current settings from disk.
    if (#args >= 2 and args[2]:any('reload')) then
        settings.reload();
        update_tones();
        print(chat.header(addon.name):append(chat.message('Settings reloaded.')));
        return;
    end

    -- Handle: /hxiclam reset - Resets ONLY the session profit.
    -- Handle: /hxiclam reset session - Resets ONLY the session profit.
    -- Handle: /hxiclam reset lifetime - Resets the lifetime profit.
    if (#args >= 2 and args[2]:any('reset')) then
        if (#args == 3 and args[3]:any('lifetime')) then
            clear_lifetime();
            print(chat.header(addon.name):append(chat.message(
                                                     'Reset hxiclam lifetime profit.')));
        else
            clear_session();
            print(chat.header(addon.name):append(chat.message(
                                                     'Reset hxiclam session profit.')));
        end
        return;
    end

    -- Handle: /hxiclam clear - Clears the current bucket and resets session profit.
    -- Handle: /hxiclam clear bucket - Clears the current bucket info.
    -- Handle: /hxiclam clear session - Resets the session profit.
    if (#args >= 2 and args[2]:any('clear')) then
        if (#args == 3 and args[3]:any('bucket')) then
            clear_bucket();
            print(chat.header(addon.name):append(chat.message(
                                                     'Cleared hxiclam bucket.')));
        elseif (#args == 3 and args[3]:any('session')) then
            clear_session();
            print(chat.header(addon.name):append(chat.message(
                                                     'Reset hxiclam session profit.')));
        else
            clear_session();
            clear_bucket();
            print(chat.header(addon.name):append(chat.message(
                                                     'Cleared hxiclam bucket and reset session profit.')));
        end
        return;
    end

    -- Handle: /hxiclam bucket rebuild - Rebuilds the bucket from the activity log.
    if (#args >= 3 and args[2]:any('bucket') and args[3]:any('rebuild')) then
        local total = rebuild_bucket_from_log();
        if (total == nil) then
            print(chat.header(addon.name):append(chat.error(
                                                     'No activity log found to rebuild the bucket from.')));
        else
            print(chat.header(addon.name):append(chat.message(
                                                     ('Rebuilt bucket from activity log: %d items, weight %s/%s.'):format(
                                                         total,
                                                         tostring(hxiclam.settings.bucket_weight),
                                                         tostring(hxiclam.settings.bucket_capacity)))));
        end
        return;
    end

    -- Handle: /hxiclam bucket on|off - Manually sets the bucket in-use status.
    if (#args >= 3 and args[2]:any('bucket') and args[3]:any('on', 'off')) then
        local active = args[3]:any('on') and true or false;
        set_bucket_active(active);
        print(chat.header(addon.name):append(chat.message(
            active and 'Bucket marked as in use.' or 'Bucket marked as not in use.')));
        return;
    end

    -- Handle: /hxiclam skill <value> - Manually sets the tracked clamming skill.
    if (#args >= 3 and args[2]:any('skill')) then
        local value = tonumber(args[3]);
        if (value ~= nil and value >= 0) then
            local old_base = base_bucket_capacity();
            hxiclam.settings.clamming_skill = value;
            -- correcting the skill to 10+, 20+ or 30+ also corrects the bucket being tracked
            if (base_bucket_capacity(value) > old_base) then
                raise_bucket_capacity();
                save_bucket();
            end
            save_character_summary();
            print(chat.header(addon.name):append(chat.message(
                                                     ('Clamming skill set to %.1f.'):format(
                                                         value))));
        else
            print_help(true);
        end
        return;
    end

    -- Handle: /hxiclam share - Shares to the channels ticked in the Share tab.
    -- Handle: /hxiclam share <s|p|l|l2|sh|yell> - Shares to that channel.
    -- Handle: /hxiclam share t <name> - Shares in a tell to <name>.
    if (#args >= 2 and args[2]:any('share')) then
        if (#args == 2) then
            share_ticked();
        else
            local map = {
                s = 'say', say = 'say', p = 'party', party = 'party', l = 'ls',
                ls = 'ls', linkshell = 'ls', l2 = 'ls2', ls2 = 'ls2',
                linkshell2 = 'ls2', sh = 'shout', shout = 'shout', yell = 'yell',
                t = 'tell', tell = 'tell'
            };
            local key = map[args[3]:lower()];
            if (key == nil) then
                print(chat.header(addon.name):append(chat.error(
                                                         'Unknown channel. Use s, p, l, l2, sh, yell or t <name>.')));
                return;
            end
            share_send({[key] = true}, args[4] or '');
        end
        print(chat.header(addon.name):append(chat.message(
                                                 tostring(hxiclam.share_status))));
        return;
    end

    -- Handle: /hxiclam theme [name] - Applies a theme preset, or lists the presets.
    if (#args >= 2 and args[2]:any('theme')) then
        if (#args >= 3) then
            if (apply_theme(args[3])) then
                print(chat.header(addon.name):append(chat.message(
                                                         'Theme set to ' ..
                                                             hxiclam.settings.theme_name ..
                                                             '.')));
            else
                print(chat.header(addon.name):append(chat.error(
                                                         'Unknown theme. Themes: ' ..
                                                             table.concat(theme_names,
                                                                          ', '))));
            end
        else
            print(chat.header(addon.name):append(chat.message(
                                                     'Current theme: ' ..
                                                         tostring(hxiclam.settings.theme_name) ..
                                                         '. Themes: ' ..
                                                         table.concat(theme_names,
                                                                      ', '))));
        end
        return;
    end

    -- Handle: /hxiclam items [on|off] - Shows/hides the per item report.
    if (#args >= 2 and args[2]:any('items')) then
        if (#args >= 3 and args[3]:any('on')) then
            hxiclam.settings.items_enabled[1] = true;
        elseif (#args >= 3 and args[3]:any('off')) then
            hxiclam.settings.items_enabled[1] = false;
        else
            hxiclam.settings.items_enabled[1] =
                not hxiclam.settings.items_enabled[1];
        end
        print(chat.header(addon.name):append(chat.message(
                                                 hxiclam.settings.items_enabled[1] and
                                                     'Item report shown.' or
                                                     'Item report hidden.')));
        return;
    end

    -- Handle: /hxiclam show - Shows the hxiclam object.
    if (#args >= 2 and args[2]:any('show')) then
        set_window_shown(true);
        return;
    end

    -- Handle: /hxiclam hide - Hides the hxiclam object.
    if (#args >= 2 and args[2]:any('hide')) then
        set_window_shown(false);
        return;
    end

    -- Handle: /hxiclam update - Updates the current pricing and weight info for items.
    -- Handle: /hxiclam update pricing - Updates the current pricing info for items.
    -- Handle: /hxiclam update weights - Updates the current weight info for items.
    if (#args >= 2 and args[2]:any('update')) then
        if (#args == 3 and args[3]:any('pricing')) then
            update_pricing();
            print(chat.header(addon.name):append(
                      chat.message('Pricing updated.')));
        elseif (#args == 3 and args[3]:any('weights')) then
            update_weights();
            print(chat.header(addon.name):append(
                      chat.message('Weights updated.')));
        else
            update_pricing();
            update_weights();
            print(chat.header(addon.name):append(chat.message(
                                                     'Pricing and weights updated.')));
        end
        return;
    end

    -- Unhandled: Print help information..
    print_help(true);
end);

----------------------------------------------------------------------------------------------------
-- Parse Digging Items + Main Logic
----------------------------------------------------------------------------------------------------
-- Chat modes players can type into: say, shout, yell, tell, party, linkshell, emote (sent 1-7,
-- received 9-15), command error, unity, linkshell 2 and assist JP/EN (sent and received).
local ignored_modes = T {
    1, 2, 3, 4, 5, 6, 7, 9, 10, 11, 12, 13, 14, 15, 157, 211, 212, 213, 214, 219,
    220, 221, 222
};

ashita.events.register('text_in', 'text_in_cb', function(e)
    local mode_id = bit.band(e.mode_modified, 0x000000FF);
    if (hxiclam.debug_mode and type(e.message) == 'string') then
        if (hxiclam.debug_count < hxiclam.debug_limit) then
            local log_path = ('%s/addons/hxiclam/debug_modes.log'):fmt(
                                 AshitaCore:GetInstallPath());
            local file = io.open(log_path, 'a');
            if (file ~= nil) then
                file:write(('[%s] mode_id=%d message=%s\n'):fmt(os.date(
                                                                    '%H:%M:%S'),
                                                                mode_id,
                                                                e.message));
                file:close();
            end
            hxiclam.debug_count = hxiclam.debug_count + 1;
        else
            hxiclam.debug_mode = false;
            print(chat.header(addon.name):append(chat.message(
                                                     'Debug limit reached; debug mode disabled.')));
        end
    end

    -- Ignore user-controlled chat channels. Clamming messages are emitted by the
    -- game/system in NPC or message-box modes, not by player say/shout/yell or
    -- linkshell/party chatter or emotes.
    if (ignored_modes:hasval(mode_id)) then return; end
    local message = e.message;
    message = string.lower(message);
    message = string.strip_colors(message);

    local bucket = string.match(message, "obtained key item: clamming kit");
    local item = string.match(message,
                              "you find a[n]? (.*) and toss it into your bucket.*");
    local bucket_upgrade = string.match(message,
                                        "your clamming capacity has increased to (%d+) ponzes!");
    local bucket_turnin = string.match(message, "you return the clamming kit");
    local overweight = string.match(message,
                                    ".*for the bucket and its bottom breaks.*");
    -- "Something jumps into your bucket and breaks through the bottom! ..."
    local incident = string.match(message, "something jumps into your bucket");

    -- "Your clamming skill has increased by 0.1 raising it to 0.6."
    -- Whole numbers arrive as "raising it to 1." so the sentence's period is stripped first.
    local skill_now = string.match(message,
                                   "your clamming skill has increased by [%d%.]+ raising it to ([%d%.]+)");
    if (skill_now ~= nil) then
        skill_now = skill_now:gsub('%.+$', '');
        local value = tonumber(skill_now);
        local old_skill = hxiclam.settings.clamming_skill;
        if (value ~= nil) then hxiclam.settings.clamming_skill = value; end

        -- count it for skill-ups per hour (the session clock starts if it hasn't yet)
        local gain = tonumber((string.match(message,
                                            "your clamming skill has increased by ([%d]+%.?[%d]*)")));
        -- The skill was already 10+, 20+ or 30+ before this skill-up but the addon didn't know (e.g.
        -- first use on this character), so the bucket in use started bigger than tracked. When
        -- this skill-up is the one that reaches 10, 20 or 30, the bucket in use keeps its size and
        -- the next kit starts bigger.
        if (value ~= nil) then
            local known_base = base_bucket_capacity(value - (gain or 0));
            if (known_base > base_bucket_capacity(old_skill or 0)) then
                hxiclam.settings.bucket_capacity = math.max(
                                                       tonumber(hxiclam.settings.bucket_capacity) or 50,
                                                       known_base);
                save_bucket();
            end
        end
        hxiclam.settings.session_skillups =
            (tonumber(hxiclam.settings.session_skillups) or 0) + 1;
        hxiclam.settings.session_skill_gain =
            (tonumber(hxiclam.settings.session_skill_gain) or 0) + (gain or 0);
        if ((tonumber(hxiclam.settings.session_start) or 0) == 0) then
            hxiclam.settings.session_start = os.time();
        end
        save_character_summary();
    end

    -- Update last attempt timestamp if any clamming action occurs
    if (bucket or item or bucket_turnin or overweight or incident) then
        hxiclam.last_attempt = ashita.time.clock()['ms']
        -- the message for a dig that breaks the bucket has both the item and the loss in it
        if (item) then record_activity(item); end
        if (bucket) then record_activity('bucket obtained'); end
        if (bucket_turnin) then record_activity('bucket turned in'); end
        if (overweight or incident) then record_activity('bucket lost'); end
        -- (no longer auto-shows the window: if you hid it, it stays hidden)
    end

    -- Clear bucket and charge the bucket cost when a bucket is obtained.
    if (bucket) then
        clear_bucket();
        set_bucket_active(true);
        if (hxiclam.settings.clamming.bucket_subtract[1]) then
            add_profit(-hxiclam.settings.clamming.bucket_cost[1]);
        end
    elseif (item) then
        hxiclam.play_tone = true;
        hxiclam.flash_pending = true;
        -- a dig proves a bucket is in use (covers loading the addon mid-bucket)
        if (hxiclam.settings.bucket_active ~= true) then
            set_bucket_active(true);
        end
        -- Restart the dig timer
        hxiclam.settings.last_dig = ashita.time.clock()['ms'];

        -- Remember when the tracked items were last found
        if (type(hxiclam.settings.last_found) ~= 'table') then
            hxiclam.settings.last_found = {};
        end
        for _, name in ipairs(hxiclam.settings.rare_items) do
            if (is_rare_item(item, name)) then
                hxiclam.settings.last_found[name] = os.time();
            end
        end

        -- Update bucket item list
        if (hxiclam.settings.bucket[item] == nil) then
            hxiclam.settings.bucket[item] = 1;
        elseif (hxiclam.settings.bucket[item] ~= nil) then
            hxiclam.settings.bucket[item] = hxiclam.settings.bucket[item] + 1;
        end

        -- Log the item
        if (hxiclam.settings.enable_logging[1]) then
            write_log('drop', item);
        end

        -- Update bucket weight
        if (hxiclam.weights[item] ~= nil) then
            hxiclam.settings.bucket_weight =
                hxiclam.settings.bucket_weight + hxiclam.weights[item];
        end

        -- Write the bucket contents to disk so a reload/relog/crash keeps them
        save_bucket();
        check_turnin_warning();
    elseif (bucket_upgrade) then
        hxiclam.settings.bucket_capacity = tonumber(bucket_upgrade);
        save_bucket();
        check_turnin_warning();
    elseif (bucket_turnin) then
        if (hxiclam.settings.bucket ~= nil) then
            local turnin_total = 0;
            for k, v in pairs(hxiclam.settings.bucket) do
                -- Add the value of the turned in items
                local price = tonumber(hxiclam.pricing[k]) or 0;
                turnin_total = turnin_total + (price * v);

                -- Log the items turned in
                if (hxiclam.settings.enable_logging[1]) then
                    for _ = 1, v do write_log('turnin', k); end
                end
            end
            add_profit(turnin_total);
            clear_bucket();
            set_bucket_active(false);
        end
    end

    if (overweight or incident) then
        clear_bucket();
        set_bucket_active(false);
    end

    -- no dig ready flash after the bucket was turned in, obtained or lost
    if (bucket or bucket_turnin or overweight or incident) then
        hxiclam.flash_pending = false;
        hxiclam.turnin_warned = false;
        hxiclam.broken_warned = false;
    end

    -- keep this character's line in the characters file up to date
    if (bucket or item or bucket_upgrade or bucket_turnin or overweight or incident) then
        save_character_summary();
    end

    -- The profit and skill are only in the settings, so save them here too: a game crash never
    -- reaches the unload event.
    if (bucket or bucket_turnin or overweight or incident or skill_now) then
        settings.save();
    end
end);

-- NPC sell price query / sale (outgoing 0x084): remember which item and how many.
ashita.events.register('packet_out', 'packet_out_cb', function(e)
    if (e.id ~= 0x084) then return; end
    local d = e.data;
    if (type(d) ~= 'string' or #d < 0x0B) then return; end
    hxiclam.npc_sell = {
        count = pk_u32(d, 0x04),
        item_id = pk_u16(d, 0x08),
        index = pk_u8(d, 0x0A)
    };
end);

-- NPC price / sale response (incoming 0x03D). Type 1 = the sale went through.
ashita.events.register('packet_in', 'packet_in_cb', function(e)
    if (e.id ~= 0x03D) then return; end
    local d = e.data;
    if (type(d) ~= 'string' or #d < 0x10) then return; end
    -- Type 0 = appraisal: Price is what the NPC pays for ONE (this is the only kind HorizonXI /
    -- LandSandBoat sends, right when you pick the item to sell). Type 1 = finished sale on retail:
    -- Price is the total for Count items.
    local kind = pk_u8(d, 0x09);
    local price = pk_u32(d, 0x04);
    local index = pk_u8(d, 0x08);
    local count = 1;
    if (kind == 1) then count = math.max(1, pk_u32(d, 0x0C)); end
    local q = hxiclam.npc_sell;

    local item_id = nil;
    if (q ~= nil and q.index == index) then
        item_id = q.item_id;
    else
        pcall(function()
            local it = AshitaCore:GetMemoryManager():GetInventory()
                           :GetContainerItem(0, index);
            if (it ~= nil) then item_id = it.Id; end
        end);
    end
    npc_price_seen(item_id, price, count);
end);

--[[
* event: d3d_present
* desc : Event called when the Direct3D device is presenting a scene.
--]]
ashita.events.register('d3d_present', 'present_cb', function()
    -- Catches a login the settings callback missed.
    if (update_char_name() ~= hxiclam.bucket_loaded_for) then load_character(); end

    render_editor();
    check_ready_sound();
    render_flash();

    local s = hxiclam.settings;

    -- Optionally only show the window in Bibiki Bay. It opens by itself on entering the zone (or
    -- logging in there), so an earlier /hxiclam hide only lasts for that visit.
    local bibiki_only = s.bibiki_only[1];
    if (bibiki_only) then
        if (hxiclam.bucket_loaded_for == nil) then
            hxiclam.bibiki_shown_for = nil;
            hxiclam.force_show[1] = false;
            return;
        end
        if (not in_bibiki_bay()) then
            hxiclam.bibiki_shown_for = nil;
            if (not hxiclam.force_show[1]) then return; end
        elseif (hxiclam.bibiki_shown_for ~= hxiclam.bucket_loaded_for) then
            hxiclam.bibiki_shown_for = hxiclam.bucket_loaded_for;
            s.visible[1] = true;
        end
    end

    -- Hide the hxiclam object if not visible..
    if (not s.visible[1]) then return; end

    -- Hide the hxiclam object if Ashita is currently hiding font objects..
    if (not AshitaCore:GetFontManager():GetVisible()) then return; end

    -- Optionally hide the window after a while without clamming (/hxiclam show brings it back).
    local hide_minutes = s.auto_hide_minutes[1];
    if (not bibiki_only and hide_minutes > 0 and
        (ashita.time.clock()['ms'] - hxiclam.last_attempt) > hide_minutes * 60000) then
        return;
    end

    local flags = bit.bor(ImGuiWindowFlags_NoDecoration,
                          ImGuiWindowFlags_AlwaysAutoResize,
                          ImGuiWindowFlags_NoFocusOnAppearing,
                          ImGuiWindowFlags_NoNav);
    if (s.lock_window[1]) then flags = bit.bor(flags, ImGuiWindowFlags_NoMove); end

    local colors, vars = push_theme(false);
    imgui.SetNextWindowBgAlpha(s.opacity[1]);
    imgui.SetNextWindowSize({-1, -1}, ImGuiCond_Always);
    if (imgui.Begin('HXIClam##Display', s.visible[1], flags)) then
        local timer_display = dig_elapsed();
        if (timer_display >= DIG_SECONDS) then
            timer_display = 'Dig Ready';
        elseif (s.dig_timer_countdown) then
            timer_display = DIG_SECONDS - timer_display;
        end

        local bucket_total = 0;
        for k, v in pairs(s.bucket) do
            if (hxiclam.pricing[k] ~= nil) then
                bucket_total = bucket_total + hxiclam.pricing[k] * v;
            end
        end

        local profit_label = 'Revenue';
        if (s.clamming.bucket_subtract[1]) then
            bucket_total = bucket_total - s.clamming.bucket_cost[1];
            profit_label = 'Profit';
        end

        local display_font_pushed = false;
        if (s.font_scale[1] ~= 1.0) then
            display_font_pushed = push_scaled_font(s.font_scale[1]);
        end

        -- Header + checkmark (green while a bucket is in use from getting the kit until
        -- turn-in / loss, red when not). A saved bucket with items also counts as in use.
        if (s.show_header[1]) then
            -- relative to the font scale pushed above
            local header_font_pushed = push_scaled_font(1.1);
            imgui.Text('Bucket Stats:');
            if (header_font_pushed) then imgui.PopFont(); end
        end

        if (s.show_checkmark[1]) then
            local bucket_in_use = s.bucket_active or next(s.bucket) ~= nil;
            if (s.show_header[1]) then imgui.SameLine(); end
            -- Colored checkmark with the box made invisible (transparent background/border).
            local clear = {0.0, 0.0, 0.0, 0.0};
            local pushed = 0;
            local function push(col, color)
                if (col ~= nil) then
                    imgui.PushStyleColor(col, color);
                    pushed = pushed + 1;
                end
            end
            push(ImGuiCol_CheckMark, bucket_in_use and s.check_on_color or
                     s.check_off_color);
            push(ImGuiCol_FrameBg, clear);
            push(ImGuiCol_FrameBgHovered, clear);
            push(ImGuiCol_FrameBgActive, clear);
            push(ImGuiCol_Border, clear);
            -- Nudge the checkmark up so it lines up with the "Bucket Stats:" text.
            -- Raise/lower this number (in pixels) to adjust.
            local CHECK_NUDGE_UP = 3.0;
            imgui.SetCursorPosY(imgui.GetCursorPosY() - CHECK_NUDGE_UP);
            -- A fresh {true} each frame keeps it checked; clicking it does nothing.
            imgui.Checkbox('##bucket_in_use', {true});
            if (pushed > 0) then imgui.PopStyleColor(pushed); end
        end

        if (s.show_bucket_weight[1]) then
            local bucket_weight_font_pushed = false;
            if (s.bucket_weight_font_scale[1] ~= 1.0) then
                bucket_weight_font_pushed = push_scaled_font(
                                                s.bucket_weight_font_scale[1]);
            end
            imgui.Text('Bucket Weight: ');
            imgui.SameLine();

            local weight_text = tostring(s.bucket_weight) .. '/' ..
                                    s.bucket_capacity;
            if ((s.bucket_capacity - s.bucket_weight) <=
                s.bucket_weight_crit_threshold[1]) then
                imgui.TextColored(s.bucket_weight_crit_color, weight_text);
            elseif ((s.bucket_capacity - s.bucket_weight) <=
                s.bucket_weight_warn_threshold[1]) then
                imgui.TextColored(s.bucket_weight_warn_color, weight_text);
            else
                imgui.Text(weight_text);
            end

            if (bucket_weight_font_pushed) then imgui.PopFont(); end
        end

        -- Warning for big buckets that break easily (shown even if the weight row is hidden).
        -- Not needed from skill 10 on (starting capacity above 50), where Bucket Mastery applies.
        if (s.bucket_break_warn[1] and base_bucket_capacity() <= 50 and
            (tonumber(s.bucket_capacity) or 0) >= s.bucket_break_capacity[1] and
            (s.bucket_active or next(s.bucket) ~= nil)) then
            imgui.TextColored(s.bucket_break_color,
                              ('WARNING: %s pz bucket breaks easily!'):format(
                                  tostring(s.bucket_capacity)));
        end

        -- Over capacity = the bucket broke; otherwise the turn in warning once the bucket
        -- weight reaches the picked color limit
        if (bucket_over_capacity()) then
            imgui.TextColored(s.bucket_weight_crit_color, s.broken_warn_text[1]);
        elseif (turnin_warning_due()) then
            imgui.TextColored(s.turnin_warn_color, 'Consider turning in bucket!');
        end

        if (s.show_dig_timer[1]) then
            imgui.Text('Dig Timer: ');
            imgui.SameLine();
            if (timer_display == 'Dig Ready') then
                imgui.TextColored(s.dig_timer_ready_color,
                                  tostring(timer_display));
            else
                imgui.Text(tostring(timer_display));
            end
        end

        if (s.show_bucket_profit[1]) then
            imgui.Text('Bucket ' .. profit_label .. ':');
            imgui.SameLine();

            if (s.enable_bucket_total_color[1]) then
                if (bucket_total <= 0) then
                    imgui.TextColored(s.negative_value_bucket_color,
                                      format_int(bucket_total) .. 'g');
                elseif (bucket_total >= s.mid_value_bucket_threshold[1] and
                    bucket_total < s.high_value_bucket_threshold[1]) then
                    imgui.TextColored(s.mid_value_bucket_color,
                                      format_int(bucket_total) .. 'g');
                elseif (bucket_total >= s.high_value_bucket_threshold[1]) then
                    imgui.TextColored(s.high_value_bucket_color,
                                      format_int(bucket_total) .. 'g');
                else
                    imgui.Text(tostring(format_int(bucket_total) .. 'g'));
                end
            else
                imgui.Text(tostring(format_int(bucket_total) .. 'g'));
            end
        end

        -- Session profit resets with /hxiclam reset, lifetime profit does not.
        if (s.show_session_profit[1]) then
            imgui.Text('Session ' .. profit_label .. ': ' ..
                           format_int(s.session_profit) .. 'g');
        end

        -- Gil per hour for this session (shows -- for the first minute).
        if (s.show_gph[1]) then
            local gph = session_gil_per_hour();
            if (gph == nil) then
                imgui.Text('Gil/Hour: --');
            else
                imgui.Text('Gil/Hour: ' .. format_int(gph) .. 'g');
            end
        end

        -- Reset session button (optionally asks for a second click)
        if (s.show_reset_button[1]) then
            local now = ashita.time.clock()['ms'];
            local confirming = s.reset_confirm[1] and
                                   now < hxiclam.reset_confirm_until;
            if (imgui.Button(confirming and
                                 'Click Again To Confirm##reset_session' or
                                 'Reset Session##reset_session')) then
                if (s.reset_confirm[1] and not confirming) then
                    hxiclam.reset_confirm_until = now + 3000;
                else
                    hxiclam.reset_confirm_until = 0;
                    clear_session();
                    print(chat.header(addon.name):append(chat.message(
                                                             'Reset hxiclam session profit.')));
                end
            end
        end

        -- Settings button: opens the settings window (same as typing /hxiclam)
        if (s.show_settings_button[1]) then
            if (s.show_reset_button[1]) then imgui.SameLine(); end
            if (imgui.Button('Settings##settings_open')) then
                hxiclam.editor.is_open[1] = not hxiclam.editor.is_open[1];
            end
        end

        -- Share button: opens a menu to pick where to send your stats
        if (s.show_share_button[1]) then
            if (s.show_reset_button[1] or s.show_settings_button[1]) then
                imgui.SameLine();
            end
            if (imgui.Button('Share##share_open')) then
                hxiclam.share_popup_tell[1] = s.share_tell_target[1] or '';
                imgui.OpenPopup('##hxiclam_share');
            end
            if (imgui.BeginPopup('##hxiclam_share')) then
                imgui.TextDisabled('Share to:');
                for _, c in ipairs(share_channels) do
                    if (c[3] ~= 'tell') then
                        if (imgui.Selectable(c[1] .. '##share_pick_' .. c[3])) then
                            share_send({[c[3]] = true});
                        end
                    end
                end
                imgui.Separator();
                imgui.PushItemWidth(110);
                imgui.InputText('##share_popup_tell', hxiclam.share_popup_tell, 32);
                imgui.PopItemWidth();
                imgui.SameLine();
                if (imgui.Button('Tell##share_popup_send')) then
                    share_send({tell = true}, hxiclam.share_popup_tell[1]);
                end
                imgui.Separator();
                if (imgui.Selectable('Ticked Channels (Share tab)##share_pick_ticked')) then
                    share_ticked();
                end
                if (hxiclam.share_status ~= nil) then
                    imgui.TextDisabled(hxiclam.share_status);
                end
                imgui.EndPopup();
            end
        end

        -- Per item report of what is in the bucket
        render_item_report();

        -- Opens a collapsible section header, or prints a plain title. Returns true when the
        -- section's rows should be drawn. Collapsible sections start open.
        local function section_header(title, id, collapsible)
            imgui.Separator();
            if (collapsible) then
                if (type(imgui.SetNextItemOpen) == 'function' and ImGuiCond_Once ~= nil) then
                    imgui.SetNextItemOpen(true, ImGuiCond_Once);
                end
                return imgui.CollapsingHeader(title .. '##' .. id);
            end
            imgui.Text(title .. ':');
            return true;
        end

        -- Finished sessions, newest first.
        local history = s.session_history;
        if (s.show_prev_sessions[1] and type(history) == 'table' and #history > 0 and
            section_header('Previous Sessions', 'prev_sessions',
                           s.prev_sessions_collapsible[1])) then
            local max_shown = math.max(1, s.prev_sessions_shown[1]);
            local remove_idx = nil;
            for i, entry in ipairs(history) do
                if (i > max_shown) then break; end
                local amount = tonumber(entry.profit) or 0;
                local stamp = '';
                if (tonumber(entry.ended) ~= nil) then
                    stamp = '  (' .. os.date('%m/%d %H:%M', entry.ended) .. ')';
                end
                -- Sessions saved before gil/hour existed have no gph, so it's just left off.
                local rate = '';
                if (tonumber(entry.gph) ~= nil) then
                    rate = '  ' .. format_int(tonumber(entry.gph)) .. 'g/hr';
                end
                -- Skill gained per hour and in total that session (older rows may lack it).
                local skill = '';
                if (s.prev_sessions_skill[1] and tonumber(entry.skill_gain) ~= nil) then
                    if (tonumber(entry.skill_per_hour) ~= nil) then
                        skill = ('  +%.1f skill/hr (+%.1f)'):format(
                                    tonumber(entry.skill_per_hour),
                                    tonumber(entry.skill_gain));
                    else
                        skill = ('  +%.1f skill'):format(tonumber(entry.skill_gain));
                    end
                end
                local text = ('%d. %sg%s%s%s'):format(i, format_int(amount), rate,
                                                      skill, stamp);
                if (s.prev_sessions_remove_buttons[1]) then
                    if (imgui.SmallButton('x##prev_remove_' .. i)) then
                        remove_idx = i;
                    end
                    imgui.SameLine();
                end
                if (s.enable_bucket_total_color[1] and amount <= 0) then
                    imgui.TextColored(s.negative_value_bucket_color, text);
                else
                    imgui.Text(text);
                end
            end
            if (remove_idx ~= nil) then table.remove(history, remove_idx); end
        end

        -- Last found items, in their own section under Previous Sessions.
        if (s.show_rare_items[1] and #s.rare_items > 0 and
            section_header('Last Found', 'rare_items', s.rare_collapsible[1])) then
            for _, name in ipairs(s.rare_items) do
                local epoch = type(s.last_found) == 'table' and
                                  s.last_found[name] or 0;
                imgui.Text(title_case(name) .. ': ' .. last_found_text(epoch));
            end
        end

        -- Other characters (from the characters file)
        if (s.show_characters[1]) then
            local list = get_characters();
            if (#list > 1 and section_header('Characters', 'characters', true)) then
                for _, c in ipairs(list) do
                    local bucket_text = c.active and
                                            ('  %s/%spz'):format(tostring(c.weight),
                                                                 tostring(c.capacity)) or '';
                    imgui.Text(('%s%s: %.1f skill%s  %sg'):format(c.name,
                                                               c.name == logs.char_name and ' *' or '',
                                                               c.skill, bucket_text,
                                                               format_int(c.lifetime)));
                end
            end
        end

        -- Skill and lifetime profit sit at the very bottom.
        if (s.show_skill[1] or s.show_skillups_per_hour[1] or s.show_lifetime[1]) then
            imgui.Separator();
        end

        if (s.show_skill[1]) then
            local skill_text = ('Clamming Skill: %.1f'):format(
                                   tonumber(s.clamming_skill) or 0);
            if (s.show_skill_rank[1]) then
                skill_text = skill_text .. (' (%s)'):format(
                                 skill_rank(s.clamming_skill));
            end
            imgui.Text(skill_text);
        end

        -- Average skill-ups per hour this session (same clock as gil/hour)
        if (s.show_skillups_per_hour[1]) then
            -- shown as skill gained (0.1, 0.2, 0.3...) rather than a count of skill-ups
            local session_gain = tonumber(s.session_skill_gain) or 0;
            local _, gain_per_hour = session_skillups_per_hour();
            if (gain_per_hour == nil) then
                imgui.Text(('Skill-Ups/Hour: --  (+%.1f this session)'):format(
                               session_gain));
            else
                imgui.Text(('Skill-Ups/Hour: +%.1f  (+%.1f this session)'):format(
                               gain_per_hour, session_gain));
            end
        end

        if (s.show_lifetime[1]) then
            imgui.Text('Lifetime ' .. profit_label .. ': ' ..
                           format_int(s.lifetime_profit) .. 'g');
        end

        if (display_font_pushed) then imgui.PopFont(); end
    end
    imgui.End();
    pop_theme(colors, vars);
end);
