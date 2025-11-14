# SpellDisplay

SpellDisplay is a lightweight World of Warcraft addon that lets you build a custom bar of spell icons. Each icon can display a short label (mouse button, modifier key, any text), so you always know which mouseover/bind is tied to each spell. It is especially helpful for healers or support specs that juggle multiple mouseover macros or click casting bindings across several characters.

## Features
- Configurable list of spells: add/remove entries manually, set spell names or IDs, optional tooltips.
- Per-character layout: icon size, spacing, label font size, vertical offset, anchor position.
- Movable display with drag and drop (unlock via config or minimap icon).
- Hide the display on characters that do not need it.
- Minimap button for quick access to settings and lock/unlock toggle.
- Works on Retail and Classic Era clients.

## Configuration
1. **Open the config window**  
   - Left-click the minimap icon (Flash Heal glyph) **or** use `/spelldisplay config`.
2. **Lock / Unlock / Visibility**  
   - Use the top buttons to lock the frame or show/hide the entire display.
3. **Adjust visuals**  
   - Icon size, label size, and label offset sliders update the bar in real time.
4. **Edit spells**  
   - For each row, enter a spell name (or numeric ID) and a label.  
   - Type `\n` (or `|n`) in the label to create multi line text (e.g., `ALT\nLEFT`).  
   - Click outside the field to apply changes. Use the `Add Spell Icon` button to add more entries or the `X` button to remove one.
5. **Move the bar**  
   - Unlock via the config/minimap button, then drag the dark overlay. Lock again when done.

Every character has its own profile. Customize once per toon and SpellDisplay will remember those settings.

## Reporting Bugs
Open an issue on the [GitHub repository](https://github.com/ivanpezzoni90/spell-display-WoW-addon) and include:
- WoW client version (Retail / Classic + patch number)
- SpellDisplay version
- Steps to reproduce the problem
- Lua error text (enable with `/console scriptErrors 1` if needed)
- Screenshots if the issue is visual

## Feedback & Feature Requests
Feedback is welcome and appreciated, just keep it kind.  
Use the same GitHub Issues page to request enhancements or share feedback. Label suggestions as “enhancement” so they are easy to track. If you prefer, leave a comment on CurseForge and link back to the GitHub issue.

## Contributing
Contributions are welcome!
1. Fork the repository and create a feature branch.
2. Make your changes (code, docs, assets). Follow the existing coding style and keep per-character behavior intact.
3. Test on Retail and/or Classic before submitting.
4. Open a Pull Request describing what you changed and why.

If you add new files or libraries, document them in the PR and update the README where appropriate.

## License
SpellDisplay is released under the **GNU General Public License v3.0 (GPL-3.0)**.
