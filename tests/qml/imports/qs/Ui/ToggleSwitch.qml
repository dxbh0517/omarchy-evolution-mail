// SPDX-License-Identifier: MIT
// Like Omarchy's: toggled() asks; the owner flips `checked`.
import QtQuick

Item {
  property bool checked: false
  property bool busy: false
  signal toggled()
  implicitWidth: 42
  implicitHeight: 24
}
