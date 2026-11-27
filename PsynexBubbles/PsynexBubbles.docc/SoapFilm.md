# The Soap Film

Why a bubble shows colours, and how the app computes them for up to 36 bubbles every frame.

## Overview

A soap film is a layer of water a few hundred nanometres thick. Light reflects from both its front and its back surface. The two reflections meet and add up for some wavelengths and cancel for others, depending on the thickness. The colour you see is what is left. Thicker film gives one set of colours, thinner film another, and the thinnest film reflects almost nothing and looks dark.

So the colour of each point depends on two numbers: the film thickness there, and the angle you look at it from. The app computes both and turns them into a colour.

## From thickness to colour

``ThinFilmTable`` builds a colour table once, when the app starts:

1. For each thickness and each viewing angle, the Airy formula gives how much light of each wavelength the film reflects.
2. That spectrum is multiplied by daylight (the D65 illuminant) and by the eye's response to each wavelength (the CIE colour matching functions, using the fit by Wyman, Sloan and Shirley).
3. The result is converted to sRGB and stored as a small 16-bit floating point image (``FilmTableImage``).

The shader then only reads this table. The ``FilmModel/analytic`` model computes the colour in the shader instead, after Belcour and Barla; the reviewer panel switches between the two to compare them.

## Where the thickness comes from

A real bubble is not one colour: bands drift, swirl and drain downwards. The app follows Ishida et al., "A Model for Soap Film Dynamics with Evolving Thickness" (2020), reduced to what a phone can afford.

Each bubble keeps a 12 × 12 grid of thicknesses in a ``FilmPatch``. 30 times a second ``FilmFlow`` moves it:

- **Drainage.** Gravity pulls the film down, so the top grows thin and the bottom thick.
- **Stirring.** A slow swirling flow stands in for the vortices on a real film.
- **Slosh.** When the bubble speeds up, the film lags behind it.
- **Forcing.** The film is pulled gently towards slowly drifting convection cells. Without this source the film evens out within a minute and the colours freeze.
- **Conservation.** The total amount of film stays the same; it only moves.

## One pass for all bubbles

Running a separate shader for each bubble is slow. ``FilmOverlayView`` instead draws every bubble's disc into one hidden `Canvas`, with the bubble's number written into the red channel. One `.colorEffect` pass then reads that number for each pixel, finds the bubble's parameters and thickness grid, and shades the pixel. This is ``FilmStrategy/indexed`` (S3). The discs are drawn without anti-aliasing, because a blended edge would decode to the wrong bubble.

Two other strategies stay for comparison in the reviewer panel: ``FilmStrategy/loop`` (S1) checks every bubble for every pixel, and ``FilmStrategy/perBubble`` (S2) draws one layer per bubble.

## Topics

### Related

- ``ThinFilmTable``
- ``FilmFlow``
- ``FilmPatch``
- ``BubbleFilm``
- ``FilmParameters``
- ``FilmOverlayView``
