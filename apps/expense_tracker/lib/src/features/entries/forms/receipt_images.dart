import 'package:flutter/widgets.dart';

import '../model/receipt_photos.dart';

/// [ReceiptPhotos] the composer and an entry's card can show: each kept
/// photo as an image, by its file name. Apart from the model, which
/// paints nothing (review 93, R93-9).
abstract interface class ReceiptImages implements ReceiptPhotos {
  /// The photo kept as [name], to draw.
  ImageProvider image(String name);
}
