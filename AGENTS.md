# Omarchy Legion

Start with [README](README.md) and [decisions](DECISIONS.md). The panel lives in [BarWidget.qml](BarWidget.qml). Hardware binding and USB frames live in [legion.py](legion.py).

```sh
scripts/check-invariants.py --self-test
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests
omarchy plugin validate .
udevadm verify udev/70-legion-lighting.rules
python3 legion.py status
python3 picture.py
python3 legion.py dry-run 42 123456
```

Keep hardware writes operator-initiated. Report USB acceptance separately from observed strip behavior.
