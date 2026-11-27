class EditablePdfTextItem {
  EditablePdfTextItem({
    required this.id,
    required this.originalText,
    required this.text,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.fontSize,
    required this.fontName,
    required this.pageIndex,
    required this.matchIndex,
    required this.isNumeric,
  });

  final String id;
  final String originalText;
  String text;
  final double x;
  final double y;
  final double width;
  final double height;
  final double fontSize;
  final String fontName;
  final int pageIndex;
  final int matchIndex;
  final bool isNumeric;

  bool get isModified => text != originalText;

  Map<String, dynamic> toEditOperationJson() => {
        'pageIndex': pageIndex,
        'originalText': originalText,
        'newText': text,
        'isNumeric': isNumeric,
        'matchIndex': matchIndex,
      };

  factory EditablePdfTextItem.fromJson(Map<String, dynamic> json) {
    final rawText = (json['text'] as String?) ?? '';
    return EditablePdfTextItem(
      id: json['id'] as String,
      originalText: rawText,
      text: rawText,
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      width: (json['width'] as num).toDouble(),
      height: (json['height'] as num).toDouble(),
      fontSize: (json['fontSize'] as num).toDouble(),
      fontName: (json['fontName'] as String?) ?? 'Helvetica',
      pageIndex: (json['pageIndex'] as num).toInt(),
      matchIndex: (json['matchIndex'] as num).toInt(),
      isNumeric: (json['isNumeric'] as bool?) ?? false,
    );
  }
}

class ExtractedPdfPageModel {
  const ExtractedPdfPageModel({
    required this.pageIndex,
    required this.width,
    required this.height,
    required this.textItems,
  });

  final int pageIndex;
  final double width;
  final double height;
  final List<EditablePdfTextItem> textItems;

  factory ExtractedPdfPageModel.fromJson(Map<String, dynamic> json) {
    final items = (json['textItems'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(EditablePdfTextItem.fromJson)
        .toList();
    return ExtractedPdfPageModel(
      pageIndex: (json['pageIndex'] as num).toInt(),
      width: (json['width'] as num).toDouble(),
      height: (json['height'] as num).toDouble(),
      textItems: items,
    );
  }
}

class ExtractedPdfDocumentModel {
  const ExtractedPdfDocumentModel({
    required this.totalPages,
    required this.pages,
  });

  final int totalPages;
  final List<ExtractedPdfPageModel> pages;

  List<EditablePdfTextItem> get modifiedItems => [
        for (final page in pages)
          for (final item in page.textItems)
            if (item.isModified) item,
      ];

  factory ExtractedPdfDocumentModel.fromJson(Map<String, dynamic> json) {
    final rawPages = (json['pages'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ExtractedPdfPageModel.fromJson)
        .toList();
    return ExtractedPdfDocumentModel(
      totalPages: (json['totalPages'] as num?)?.toInt() ?? rawPages.length,
      pages: rawPages,
    );
  }
}
