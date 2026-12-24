import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Zdjęcie gotowe do wysłania: duże i miniatura, bez danych z aparatu.
class ReviewPhoto {
  const ReviewPhoto({required this.full, required this.small});

  final Uint8List full;
  final Uint8List small;
}

/// Najwięcej zdjęć przy jednej ocenie. Tego samego limitu pilnuje baza.
const maxReviewPhotos = 3;

/// Dłuższy bok zdjęcia i miniatury w pikselach.
const _fullSide = 1400;
const _smallSide = 480;

/// Pokazuje aparat albo galerię. Pusta lista oznacza rezygnację.
Future<List<ReviewPhoto>> pickReviewPhotos({required bool camera, required int limit}) async {
  final picker = ImagePicker();
  // Telefon zmniejsza zdjęcie sam, bo robi to dużo szybciej niż Dart.
  const side = _fullSide * 1.0;
  final files = camera
      ? [await picker.pickImage(source: ImageSource.camera, maxWidth: side, maxHeight: side, imageQuality: 92)]
      : limit == 1
      ? [await picker.pickImage(source: ImageSource.gallery, maxWidth: side, maxHeight: side, imageQuality: 92)]
      : await picker.pickMultiImage(maxWidth: side, maxHeight: side, imageQuality: 92, limit: limit);
  return [
    // Starsze Androidy nie pilnują limitu w galerii.
    for (final file in files.nonNulls.take(limit)) await compute(prepareReviewPhoto, await file.readAsBytes()),
  ];
}

/// Obraca, zmniejsza i zapisuje od nowa. Znika przy tym cały EXIF, także miejsce zrobienia zdjęcia.
ReviewPhoto prepareReviewPhoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Nieznany format zdjęcia');
  final image = img.bakeOrientation(decoded);
  final full = _fit(image, _fullSide);
  var jpg = _jpg(full, 80);
  // Zasobnik przyjmuje pliki do 1 MB.
  if (jpg.length > 1000000) jpg = _jpg(full, 55);
  return ReviewPhoto(full: jpg, small: _jpg(_fit(full, _smallSide), 75));
}

img.Image _fit(img.Image image, int side) {
  if (image.width <= side && image.height <= side) return image;
  return image.width >= image.height
      ? img.copyResize(image, width: side, interpolation: img.Interpolation.average)
      : img.copyResize(image, height: side, interpolation: img.Interpolation.average);
}

Uint8List _jpg(img.Image image, int quality) {
  image.exif = img.ExifData();
  return img.encodeJpg(image, quality: quality, chroma: img.JpegChroma.yuv420);
}
