// ignore_for_file: prefer_final_fields, overridden_fields, always_put_control_body_on_new_line

part of 'official.dart';

class _ExtendedPagePosition extends _PagePosition {
  _ExtendedPagePosition({
    required super.physics,
    required super.context,
    super.initialPage = 0,
    super.keepPage = true,
    super.viewportFraction = 1.0,
    super.oldPosition,
    double pageSpacing = 0.0,
  }) : _pageSpacing = pageSpacing;
  double _pageSpacing;
  double get pageSpacing => _pageSpacing;
  set pageSpacing(double value) {
    if (_pageSpacing != value) {
      final double? oldPage = page;
      _pageSpacing = value;
      if (oldPage != null) forcePixels(getPixelsFromPage(oldPage));
    }
  }

  // The sliver reports whole page strides, including the final gap.
  // Stop scrolling at the end of the last page.
  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    return super.applyContentDimensions(
      minScrollExtent,
      math.max(minScrollExtent, maxScrollExtent - pageSpacing),
    );
  }

  // PageMetrics multiplies this dimension by viewportFraction. Only the
  // child should be scaled, so keep the full gap between adjacent pages.
  @override
  double get viewportDimension =>
      super.viewportDimension + pageSpacing / viewportFraction;

  @override
  bool applyViewportDimension(double viewportDimension) {
    if (hasViewportDimension && viewportDimension == super.viewportDimension) {
      return true;
    }

    final double? oldPixels = hasPixels ? pixels : null;
    final double page =
        oldPixels == null
            ? _pageToUseOnStartup
            : _cachedPage ??
                getPageFromPixels(oldPixels, this.viewportDimension);
    final bool result = super.applyViewportDimension(viewportDimension);
    final double newPixels = getPixelsFromPage(page);

    // If the viewportDimension is zero, cache the page
    // in case the viewport is resized to be non-zero.
    _cachedPage = (viewportDimension == 0.0) ? page : null;
    if (newPixels != oldPixels) {
      correctPixels(newPixels);
      return false;
    }
    return result;
  }
}
