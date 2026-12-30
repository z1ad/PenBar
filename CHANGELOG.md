# Changelog

Each release on GitHub uses its section below as the release notes.

## Unreleased

### New

- **Crop a screenshot with the pen**: tap Screenshot, draw a box, and that piece
  of the screen is copied, ready to paste. PenBar's own windows aren't in the
  picture. For Windows' screenshot instead, see Settings → Customise.
- **Slide along Space to move the text cursor**, one character at a time. With
  Shift on, it selects. Turn it off in Settings → Keyboard.

## 1.3.1

**Updating from 1.2.0 or 1.3.0:** those versions ignore the first Exit, so choose
Exit twice, then replace PenBar.exe. Your settings carry over.

### New

- **Copy and Paste on the pad** (Settings → Pad → Also on the pad), next to
  Dictate, Undo and Redo.

### Fixed

- **Exit** (in Settings and the tray menu) did nothing the first time.
- **Reset to defaults** and **Import** didn't restart PenBar, so the new
  settings didn't take effect.
- Starting PenBar while it was already running didn't replace the old one.
- Shortcuts with a number, such as Ctrl+Shift+2, now send the number key itself
  whatever your Windows keyboard layout, and the keys keep showing the numbers.

## 1.3.0

PenBar 1.3.0 lets you arrange almost everything: the toolbar, the pad, the
keyboard and what its keys do. It also speaks 15 more languages.

### New: the toolbar

- **Buttons of your own** (Settings → Apps → Add button): type a saved text,
  press a shortcut or open a website.
- **Any order** (Settings → Toolbar → Change the order): move every button and
  gap, and put Settings, Dock and Move at the start or the end.
- **Keep the whole toolbar open** when the pad is closed, or keep it minimal
  when the pad opens.
- **Your own colours** for the theme and the ink, **sliders** for the size of
  the buttons and labels, and an **Extra large** size.
- **Fade** the toolbar while it isn't used, or **tuck it into the edge** it is
  docked to (Settings → Customise).
- **Settings for one app** (Settings → Apps): its own buttons, no toolbar, or a
  pad that always or never opens there.

### New: the pad and keyboard

- **Change what keys do** (Settings → Keyboard), on every keyboard screen: another
  symbol, a text such as a web address, a shortcut or a website.
- **More layouts**: German, Spanish, Swedish / Finnish, Danish, Norwegian,
  Turkish, alphabetical, or **your own letters**.
- **Split** the keyboard for two thumbs, or move it to one side for one hand.
  The number row can be hidden, and keys and their text can be bigger.
- **Arrange the pad** (Settings → Pad): keyboard above or below the
  handwriting, which side the buttons are on, Dictate / Undo / Redo on the
  pad, and where it opens.
- **16 languages** for suggestions, swiping, handwriting and offline dictation
  (Settings → Typing). It follows Windows' language unless you pick one.
  Handwriting and dictation need that language installed in Windows.
- **Learn the words you use often** (off by default; kept on your PC only).
- **Capitals at the start of a sentence**, and **Space twice for a full stop**.
  Both can be turned off.
- **Pen-only writing**, so fingers leave no ink.
- **Open the pad with a shortcut** or the top button of a Bluetooth pen
  (Settings → General).
- **Exit PenBar** from the Settings window.
- Missing accents, such as ą, ě, ő, ř, ş, ț and ů, when you hold a key.

### Changed

- **Shift + Backspace no longer clears the whole text box**, because one slip
  could empty a document. Turn it back on in Settings → Typing.
- Suggestions and swiping are now in Windows' language if PenBar has it.
  Choose English in Settings → Typing to go back.

### Fixed

- Suggestions, Clear and Undo could delete text in the wrong place after you
  tapped somewhere else.
- Shift now works with Enter, Tab, the arrows and the F keys, and no longer
  stays on after a shortcut such as Ctrl+Shift+C.
- The toolbar and pad go back to their edges when the screen turns or changes
  size, and the toolbar can stay on a second monitor.
- The toolbar opens in tablet mode, as it was meant to.
- No more space before a full stop or comma after a swiped word.
- Offline dictation says why it can't listen, instead of staying lit.
- PenBar does less in the background, which is easier on the battery.

## 1.2.0

PenBar 1.2.0 puts your apps on the toolbar and adds colour themes, and the
toolbar and handwriting panel are easier to fit to how you work.

### New

- **App buttons**: open Claude, ChatGPT, Antigravity, Paint, OneNote, Notepad,
  Terminal and more from the toolbar, or add any program. A **+ button** on
  the toolbar adds one without opening Settings.
- **2 or 3 rows** (horizontal bar) or **columns** (vertical bar).
- **Themes** (Settings → Customise): Match Windows (the default, light or
  dark as Windows is), Dark, Light, Blue, Green, Purple, Pink, Orange, Yellow,
  Silver and Black. An app icon that would blend into the theme (a white logo
  on a light theme) gets an outline.
- **Minimize button** (off by default): just before the move handle, it
  shrinks the toolbar back to its minimal view.
- **Customise** tab: keyboard layout (QWERTY, AZERTY, QWERTZ, Dvorak,
  Colemak), Shift symbols on the keys, how long to hold a key for accents,
  ink colour and thickness.
- **Export, import and reset** your settings.
- **Tiny** button size.
- **Stays on top** of other windows, even after Show Desktop or Alt+Tab.
  Full-screen videos and games can still cover it (Settings → General).

### Improved

- The handwriting panel's Space, Backspace, Tab and Enter now sit along the
  bottom, next to the resize corner, so the panel can be made much shorter.
  You can write across the whole panel, around those buttons.
- The pad's buttons (move, close…) match the toolbar's buttons: the same size,
  and square when the bar is vertical.
- The move handle is now at the end of the toolbar.
- Settings → Toolbar is one table: tick each button for the toolbar and for
  the minimal view. The dock and move buttons and the app buttons (as a group)
  can be hidden, or added to the minimal view.
- Closing the pad puts the toolbar back the way it was before the pad opened:
  it only shrinks to the minimal view if it was minimal before.
- On a vertical bar with 2 or 3 columns, the move handle is centred.
- The pen can be hidden from the toolbar or from the minimal view (it comes
  back if the minimal view would otherwise be empty). Settings always stays.
- Settings are regrouped, with General first: the + button option is in
  Toolbar, and full-screen apps and updates are in General. Resetting the bar
  and pad positions is in the tray menu.
- Double-tapping Shift now turns on Caps Lock (it took three taps).

## 1.1.0

PenBar is now a full input toolbar: handwriting, a keyboard, and voice, with
one tap to switch between them.

### New

- **PenBar keyboard**, with:
  - **Swipe typing**, with no start-up delay.
  - **Word suggestions** as you type. Tap one to finish the word.
  - **Hold a key for accents** and extra symbols (é, ñ, ü, €, …).
  - **Shift shows symbols** on the number keys (Shift+2 = @). **Shift +
    Backspace clears** the text box.
  - A number row, a **symbols page laid out like a real keyboard**, and a
    second page with **F1–F12, arrows, Home/End, PgUp/PgDn, Esc and Del**.
  - **Ctrl, Alt and Win** keys that stay on for the next key, so Ctrl+S or
    Alt+F4 work.
  - An **emoji** button.
- **One-tap swap** between handwriting and the keyboard on the pad.
- **Dictate** button: Windows voice typing, or an instant offline mode (tray
  menu → Dictation).
- **Default** button opens the Windows touch keyboard.
- **Dock on the left edge** as well as right, top and bottom. Drag it away from
  an edge to float it, and back to an edge to dock it again.
- **Labels on or off** for a thinner bar.
- **Minimized bar** keeps Write, Keyboard and Dictate one tap away, as a row
  or a column to match how it's docked.
- **Resizable pad**: drag the corner, or tap it to shrink to the smallest
  size.
- **Dark theme** for the pad and keyboard.
- **Undo and Redo on the pad**, and Space / Backspace / Tab / Enter beside the
  writing area.
- **Tooltips** on every button.

### Improved

- **Palm rejection is automatic**: touches outside the writing area are
  ignored, and the pen wins over a finger. The toggle is gone.
- **Clear** only appears when there's ink or there are suggestions to clear.
- The minimize arrow points the way the bar opens.
- Faster, flicker-free drawing when typing, moving and docking the bar.

### Fixed

- The bar no longer draws only partly when it expands.
- The bar no longer pauses briefly after you drag or undock it.

## 1.0.0

First release: a floating pen toolbar and handwriting pad for Windows 11
tablets and 2-in-1s.

- **Handwriting pad**: write, pause, and the text is typed into your app. Tap
  a suggestion to fix a misread word. Works offline using Windows' own
  recognizer.
- **Palm Rejection** (toggle on the pad): only the pen writes.
- **Word-by-word Undo / Redo** for handwritten text.
- **Buttons**: Write, Keyboard, Undo, Redo, Copy, Paste, Backspace, Tab,
  Enter, Last App, Task View, Screenshot, Dock.
- **Docking** to the right, top or bottom edge, or floating.
- **Auto-minimize** when the keyboard is attached; expands in tablet mode.
- **Start with Windows** (tray option).
