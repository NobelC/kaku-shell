pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    // Exact match by lowercase app_id
    readonly property var exactMap: ({
        // Terminals
        "com.mitchellh.ghostty": "󰆍",
        "ghostty": "󰆍",
        "kitty": "󰆍",
        "alacritty": "󰆍",

        // Browsers
        "zen": "󰈹",
        "zen-alpha": "󰈹",
        "app.zen_browser.zen": "󰈹",
        "firefox": "󰈹",
        "chromium": "",
        "brave-browser": "",

        // Editors and IDEs
        "nvim": "",
        "neovide": "",
        "code": "󰨞",
        "code-oss": "󰨞",

        // Art, design, and emulation
        "org.kde.krita": "",
        "krita": "",
        "io.mgba.mgba": "󰊴",
        "mgba-qt": "󰊴",
        "mgba": "󰊴",
        "org.inkscape.inkscape": "",
        "gimp": "",
        "blender": "󰂫",

        // Security and utilities
        "org.keepassxc.keepassxc": "󰌋",
        "keepassxc": "󰌋",
        "org.gnome.nautilus": "󰉋",
        "thunar": "󰉋",
        "org.pwmt.zathura": "",
        "org.kde.okular": "",
        "mpv": "",
        "obs": "󰑋",

        // Web and media apps
        "whatsapp": "",
        "youtube-music": "󰎆",
        "youtube": "",
        "spotify": "",
        "simpmusic": "󰎆",
        "github": "",
        "telegram": "",
        "gemini": "󰚩",
        "chatgpt": "󰚩",
        "claude": "󰚩",
        "gmail": "󰊫",
        "notion": "󰈙",

        // Chromium/Brave --app fallbacks
        "chrome-music.youtube.com__-default": "󰎆",
        "chrome-open.spotify.com__-default": "",
        "chrome-web.whatsapp.com__-default": "",
        "chrome-github.com__-default": "",
        "chrome-chatgpt.com__-default": "󰚩",
        "chrome-gemini.google.com__app-default": "󰚩"
    })

    // Fallback keyword match on title or app_id (TUIs in Ghostty)
    readonly property var keywordRules: [
        { keys: ["nvim", "neovim"], glyph: "" },
        { keys: ["keepass"], glyph: "󰌋" },
        { keys: ["krita"], glyph: "" },
        { keys: ["mgba", "game boy", "retroarch"], glyph: "󰊴" },
        { keys: ["whatsapp"], glyph: "" },
        { keys: ["spotify"], glyph: "" },
        { keys: ["youtube music", "youtube-music", "simpmusic"], glyph: "󰎆" },
        { keys: ["youtube"], glyph: "" },
        { keys: ["github"], glyph: "" },
        { keys: ["telegram"], glyph: "" },
        { keys: ["gemini", "chatgpt", "claude", "perplexity"], glyph: "󰚩" },
        { keys: ["gmail", "outlook", "proton mail"], glyph: "󰊫" },
        { keys: ["notion", "obsidian"], glyph: "󰈙" },
        { keys: ["btop", "htop"], glyph: "󰍛" },
        { keys: ["yazi", "ranger", "lf"], glyph: "󰉋" },
        { keys: ["docker", "lazydocker"], glyph: "" },
        { keys: ["git", "lazygit"], glyph: "󰊢" },
        { keys: [".pdf", "zathura"], glyph: "" },
        { keys: ["ghostty", "kitty", "terminal"], glyph: "󰆍" },
        { keys: ["zen", "firefox"], glyph: "󰈹" }
    ]

    function resolve(appId, title) {
        const id = (appId || "").toLowerCase().trim();
        const t = (title || "").toLowerCase().trim();

        if (exactMap[id] !== undefined) {
            return exactMap[id];
        }

        for (let i = 0; i < keywordRules.length; i++) {
            const rule = keywordRules[i];
            for (let j = 0; j < rule.keys.length; j++) {
                const k = rule.keys[j];
                if (t.includes(k) || id.includes(k)) {
                    return rule.glyph;
                }
            }
        }

        return "󰣆";
    }
}
