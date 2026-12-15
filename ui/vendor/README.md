Lithic comes from Ryoku-dev/ryoku at 6a6265b3086dacba367e463ad9638dad0656382e.
Run `docs/lithic/library/qml/install.sh "$PWD/ui/vendor/qml"` from the
RyoManager checkout using the script in the desktop source tree to refresh it.
The module uses the project's GPLv3 license. The bundled font licenses are
next to the fonts in go/fonts.

RyoManager patches Tooltip.qml to read Lithic.style.look.layer
for the enter transition. Keep this change on refresh until the shared
component no longer reads the undefined root._s.
