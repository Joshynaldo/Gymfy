import 'dart:io';

import 'package:flutter/material.dart';

/// A picture the user picked for their own exercise, decoded no wider than
/// the screen it is shown on.
///
/// The picker deliberately does not resize — that would flatten an animated
/// GIF into one frame — so the file is whatever the camera wrote, often 12 to
/// 50 megapixels. Decoded as is, that is 48 to 200 MB of bitmap uploaded
/// during the push into the detail screen, which stutters the transition and
/// pushes most of the library's thumbnails out of the image cache. It is only
/// ever drawn into a square no wider than the screen, so that is the most it
/// is decoded to. The aspect ratio is kept and a small picture is never
/// enlarged, so it looks exactly as before. An animated source is played at
/// full size regardless: the decoder ignores a target size for those.
///
/// Sized from the screen rather than from a `LayoutBuilder` on purpose: the
/// detail screen's image sits in a Hero, and a size read from layout would
/// change on every frame of a flight — a new cache key, and so a fresh
/// decode, per frame.
class CustomExerciseImage extends StatelessWidget {
  const CustomExerciseImage({super.key, required this.file, this.errorBuilder});

  final File file;

  /// What to show when the file is missing or unreadable.
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) {
    final screenPixels =
        (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round();

    return Image.file(
      file,
      fit: BoxFit.contain,
      // A window with no size yet (the first frame on some phones) has
      // nothing to bound the decode by, and zero is not a valid width.
      cacheWidth: screenPixels > 0 ? screenPixels : null,
      errorBuilder: errorBuilder,
    );
  }
}
