// A subset of upstream darling-cocotron's CTFontSPI.h (commit 8b2ac25ef), only the SwiftUI font SPIs ported here.
#import <CoreText/CTFont.h>
#import <CoreText/CTFontDescriptor.h>

CORETEXT_EXPORT CGFloat CTFontGetWeight(CTFontRef font);
CORETEXT_EXPORT CFCharacterSetRef CTFontCopySystemUIFontExcessiveLineHeightCharacterSet(void);
CORETEXT_EXPORT CFStringRef CTFontCopyTallestTextStyleLanguageForString(CFStringRef string);
CORETEXT_EXPORT bool CTFontGetLanguageAwareOutsets(CTFontRef font, CGFloat *left, CGFloat *top, CGFloat *right, CGFloat *bottom);
CORETEXT_EXPORT bool CTFontGetClippingMetrics(CTFontRef font, CGFloat *ascent, CGFloat *descent);
CORETEXT_EXPORT CGFloat CTFontDescriptorGetWeight(CTFontDescriptorRef descriptor);
CORETEXT_EXPORT uint8_t CTParagraphStyleGetCompositionLanguageForLanguage(CFStringRef language);
