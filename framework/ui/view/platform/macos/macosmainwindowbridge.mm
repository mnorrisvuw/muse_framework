/*
 * SPDX-License-Identifier: GPL-3.0-only
 * MuseScore-CLA-applies
 *
 * MuseScore Studio
 * Music Composition & Notation
 *
 * Copyright (C) 2021 MuseScore Limited and others
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License version 3 as
 * published by the Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */
#include "macosmainwindowbridge.h"

#include <Cocoa/Cocoa.h>
#include <QWindow>

using namespace muse::ui;

static NSWindow* nsWindowForQWindow(QWindow* qWindow)
{
    if (!qWindow) {
        return nullptr;
    }

    NSView* nsView = (__bridge NSView*)reinterpret_cast<void*>(qWindow->winId());
    NSWindow* nsWindow = [nsView window];
    return nsWindow;
}

// Restore the system's double-click behaviour for the transparent title bar.
static NSEvent* handleTitleBarDoubleClick(NSWindow* window, NSEvent* event, NSRect& frameBeforeFill)
{
    if (event.window != window || event.clickCount != 2 || !window.titlebarAppearsTransparent
        || event.locationInWindow.y < NSMaxY(window.contentLayoutRect)
        || (window.styleMask & NSWindowStyleMaskFullScreen)) {
        return event;
    }

    NSView* hit = [window.contentView.superview hitTest:event.locationInWindow];
    for (NSView* view = hit; view; view = view.superview) {
        if ([view isKindOfClass:[NSControl class]]) {
            return event;
        }
    }

    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSString* action = [defaults stringForKey:@"AppleActionOnDoubleClick"];
    if ([action isEqualToString:@"Fill"] && window.screen) {
        NSRect available = window.screen.visibleFrame;
        if (!NSEqualRects(window.frame, available)) {
            frameBeforeFill = window.frame;
            [window setFrame:available display:YES animate:YES];
        } else if (!NSIsEmptyRect(frameBeforeFill)) {
            [window setFrame:frameBeforeFill display:YES animate:YES];
            frameBeforeFill = NSZeroRect;
        } else {
            [window performZoom:nil];
        }
    } else if ([action isEqualToString:@"Minimize"] || (!action && [defaults boolForKey:@"AppleMiniaturizeOnDoubleClick"])) {
        [window performMiniaturize:nil];
    } else if (!action || [action isEqualToString:@"Maximize"] || [action isEqualToString:@"Zoom"]) {
        [window performZoom:nil];
    }
    return nil;
}

MacOSMainWindowBridge::MacOSMainWindowBridge(QObject* parent)
    : MainWindowBridge(parent)
{
}

void MacOSMainWindowBridge::init()
{
    MainWindowBridge::init();

    uiConfiguration()->applyPlatformStyle(m_window);

    NSWindow* window = nsWindowForQWindow(m_window);
    __block NSRect frameBeforeFill = NSZeroRect;
    id monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown
                  handler:^NSEvent*(NSEvent* event) {
                      return handleTitleBarDoubleClick(window, event, frameBeforeFill);
                  }];
    connect(this, &QObject::destroyed, [monitor]() {
        [NSEvent removeMonitor:monitor];
    });

    uiConfiguration()->currentThemeChanged().onNotify(this, [this]() {
        uiConfiguration()->applyPlatformStyle(m_window);
    });
}

bool MacOSMainWindowBridge::fileModified() const
{
    //! NOTE QWindow misses an API for this, so we'll do it ourselves.
    NSWindow* nsWindow = nsWindowForQWindow(m_window);
    if (!nsWindow) {
        return false;
    }

    return [nsWindow isDocumentEdited];
}

void MacOSMainWindowBridge::setFileModified(bool modified)
{
    NSWindow* nsWindow = nsWindowForQWindow(m_window);
    if (!nsWindow) {
        return;
    }

    if ([nsWindow isDocumentEdited] == modified) {
        return;
    }

    [nsWindow setDocumentEdited:modified];
    emit fileModifiedChanged();
}
