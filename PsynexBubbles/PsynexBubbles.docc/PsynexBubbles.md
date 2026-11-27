# ``PsynexBubbles``

An onboarding scene where people's faces float in soap bubbles, and the user pops them to begin with themselves.

## Overview

The app opens on one bubble, the seed, resting near the bottom of the screen. Pulling it up past the middle bursts it into a cloud of bubbles, each with a face inside. The user pops them one by one; the last bubble turns into the "you" mark and becomes the start button.

The code has three layers:

- **Business logic.** Plain value types that know nothing about SwiftUI: the physics in ``BubbleSimulation``, the film flow in ``FilmFlow``, the colour table in ``ThinFilmTable``, and the services for motion, haptics, sound and device state.
- **Presentation logic.** ``BubblesViewModel`` drives the scene through the ``BubblesPhase`` state machine. ``OnboardingCoordinator`` owns navigation and the reviewer panel.
- **Rendering.** A `Canvas` draws portraits (``BubbleFieldView``), and Metal shaders draw the soap film (``FilmOverlayView``) and the background (``AmbientBackgroundView``).

Everything is wired by hand in ``AppDependencies``. The app has no third-party packages.

Start with <doc:HowAFrameWorks>, then <doc:SoapFilm>.

## Topics

### Articles

- <doc:HowAFrameWorks>
- <doc:SoapFilm>
- <doc:AccessibilityModes>

### App and navigation

- ``PsynexBubblesApp``
- ``AppDependencies``
- ``RootView``
- ``RootViewModel``
- ``OnboardingCoordinator``
- ``OnboardingCoordinatorView``
- ``FinishedView``

### The bubble scene

- ``BubblesScreen``
- ``BubblesViewModelType``
- ``BubblesViewModel``
- ``BubblesPhase``
- ``BubblesAction``
- ``PresentationMode``
- ``AccessibilitySettings``
- ``SceneGeometry``
- ``IntroTimeline``

### Physics

- ``BubbleSimulation``
- ``SimulationConfiguration``
- ``SimulationInput``
- ``SimulationEvents``
- ``BubbleBody``
- ``BurstEmitter``
- ``AirFlow``
- ``DeformationSpring``
- ``TiltMapper``
- ``StillBubble``
- ``SeededGenerator``

### Scene data

- ``BubbleFrame``
- ``BubbleSprite``
- ``BubbleID``
- ``BubbleSizeClass``
- ``Person``
- ``SceneLayout``
- ``SceneRect``

### Soap film

- ``FilmFlow``
- ``FilmPatch``
- ``ThinFilmTable``
- ``FilmTableImage``
- ``BubbleFilm``
- ``FilmParameters``
- ``FilmScene``
- ``FilmStrategy``
- ``FilmModel``
- ``DropletField``

### Drawing

- ``BubbleFieldView``
- ``BubblePainter``
- ``FilmOverlayView``
- ``AmbientBackgroundView``
- ``StartButton``
- ``SkipButton``
- ``SeedHintView``
- ``StillCaptionView``
- ``HintRevealRenderer``

### Frame loop and quality

- ``FrameDriving``
- ``DisplayLinkDriver``
- ``FrameTick``
- ``FramePace``
- ``QualityGovernor``
- ``QualityTier``
- ``PerformanceMeter``
- ``PerformanceReadout``

### Feedback and device state

- ``FeedbackServiceProtocol``
- ``FeedbackEngine``
- ``FeedbackEvent``
- ``PopSoundSynthesizer``
- ``MotionServiceProtocol``
- ``MotionService``
- ``DeviceConditionsServiceProtocol``
- ``DeviceConditionsService``
- ``DeviceConditions``

### Assets

- ``SceneAssets``
- ``SceneAssetsLoaderType``
- ``SceneAssetsLoader``
- ``PortraitRepositoryProtocol``
- ``PortraitRepository``

### Reviewer tools

- ``ReviewerOverrides``
- ``ReviewerPanelView``
- ``PerformanceHUDView``

### Design system

- ``Spacing``
- ``MotionTokens``
- ``SystemSymbol``
- ``AccessibilityOrder``
- ``LogCategory``
