//
//  Actions.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// A callback with no input, used for button taps and navigation events.
typealias EmptyAction = () -> Void
/// A callback the frame driver calls once per display refresh with that frame's ``FrameTick``.
typealias FrameTickAction = (FrameTick) -> Void
/// A callback that receives one ``Droplet`` of the pop spray.
typealias DropletAction = (Droplet) -> Void
