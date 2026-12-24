import 'package:material_ui/material_ui.dart';

import '../photo.dart';

/// Zdjęcia na pełnym ekranie, z przybliżaniem i przewijaniem.
class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.urls, required this.first, required this.author, required this.close});

  final List<String> urls;
  final int first;
  final String author;

  /// Podpis przycisku zamykania.
  final String close;

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final _pages = PageController(initialPage: widget.first);
  late int _page = widget.first;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      leading: IconButton(
        tooltip: widget.close,
        icon: const Icon(Icons.close),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(
        widget.urls.length == 1 ? widget.author : '${widget.author} · ${_page + 1}/${widget.urls.length}',
        style: const TextStyle(color: Colors.white, fontSize: 16),
      ),
    ),
    body: PageView.builder(
      controller: _pages,
      itemCount: widget.urls.length,
      onPageChanged: (page) => setState(() => _page = page),
      itemBuilder: (_, i) => InteractiveViewer(
        maxScale: 5,
        child: Center(
          child: Image(
            image: PhotoImage(widget.urls[i]),
            fit: BoxFit.contain,
            loadingBuilder: (_, child, progress) =>
                progress == null ? child : const CircularProgressIndicator(color: Colors.white),
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 56),
          ),
        ),
      ),
    ),
  );
}
