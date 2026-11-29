// SPDX-License-Identifier: MIT
import QtQuick

Item {
  property bool blocked: false
  signal closeRequested()
  signal tabRequested(int direction)
  signal returnRequested()
}
