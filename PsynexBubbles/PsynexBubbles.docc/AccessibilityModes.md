# Accessibility Modes

How the scene changes with the system accessibility settings.

## Overview

``BubblesScreen`` reads the settings from the SwiftUI environment and passes them to ``BubblesViewModel/accessibilityChanged(_:)`` as ``AccessibilitySettings``. The view model turns them into a ``PresentationMode`` and a matte look. The reviewer panel can force both, through ``ReviewerOverrides``.

## Still mode

Reduce Motion, VoiceOver and Switch Control turn on ``PresentationMode/still``. Popping moving bubbles by touch cannot be done by ear or with a switch, and motion is exactly what Reduce Motion asks to avoid.

The screen then shows one bubble with the "you" mark, the sentence "The others will open later", the start button and Skip. ``StillBubble`` builds that bubble without a simulation: its film runs for three seconds once and then stays frozen. The display link, the physics and the motion sensors never start.

VoiceOver reads the sentence first, then the start button, then Skip (``AccessibilityOrder``).

## Matte look

Reduce Transparency removes the soap film and the moving background. Bubbles get a plain outline on a solid canvas, and a pop shows as an outline that widens and fades.

## Smaller changes

- **Increase Contrast.** Text in the ink colour and thicker outlines.
- **Reduce Highlighting Effects.** The highlight on the film stays in place instead of following the tilt.
- **Dynamic Type.** All text uses text styles. At the largest sizes the still caption shrinks only to fit between the top buttons and the bubble.

Changing a setting while the app runs switches the mode on the spot; the text fades in or out over 0.3 s.

## Topics

### Related

- ``PresentationMode``
- ``AccessibilitySettings``
- ``StillBubble``
- ``StillCaptionView``
