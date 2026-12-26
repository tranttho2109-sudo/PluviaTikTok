#import "TC6UIStyle.h"
#import <math.h>

UIImage *TC6GlossyBlackBarImage(CGFloat height) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(4.0f, height), YES, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[16] = {
        0.29f, 0.29f, 0.30f, 1.0f,
        0.16f, 0.16f, 0.17f, 1.0f,
        0.07f, 0.07f, 0.08f, 1.0f,
        0.02f, 0.02f, 0.03f, 1.0f
    };
    CGFloat locs[4] = { 0.0f, 0.495f, 0.505f, 1.0f };
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 4);
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, height), 0);
    CGGradientRelease(g);
    CGColorSpaceRelease(cs);

    [[UIColor colorWithWhite:1.0f alpha:0.20f] setFill];
    CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, 4.0f, 1.0f));
    [[UIColor blackColor] setFill];
    CGContextFillRect(ctx, CGRectMake(0.0f, height - 1.0f, 4.0f, 1.0f));

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

UIImage *TC6GlossyBlueBarImage(CGFloat height) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(4.0f, height), YES, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    // Classic iOS 6 slate-blue UINavigationBar gradient (exact Screenshots 2 & 3!)
    CGFloat comps[16] = {
        0.69f, 0.75f, 0.83f, 1.0f,
        0.52f, 0.61f, 0.72f, 1.0f,
        0.43f, 0.53f, 0.65f, 1.0f,
        0.35f, 0.46f, 0.59f, 1.0f
    };
    CGFloat locs[4] = { 0.0f, 0.495f, 0.505f, 1.0f };
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 4);
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, height), 0);
    CGGradientRelease(g);
    CGColorSpaceRelease(cs);

    [[UIColor colorWithWhite:1.0f alpha:0.35f] setFill];
    CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, 4.0f, 1.0f));
    [[UIColor colorWithRed:0.18f green:0.24f blue:0.33f alpha:1.0f] setFill];
    CGContextFillRect(ctx, CGRectMake(0.0f, height - 1.0f, 4.0f, 1.0f));

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

UIImage *TC6GlossySilverBarImage(CGFloat height) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(4.0f, height), YES, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[8] = {
        0.85f, 0.88f, 0.91f, 1.0f,
        0.68f, 0.73f, 0.78f, 1.0f
    };
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, height), 0);
    CGGradientRelease(g);
    CGColorSpaceRelease(cs);

    [[UIColor colorWithWhite:1.0f alpha:0.65f] setFill];
    CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, 4.0f, 1.0f));
    [[UIColor colorWithRed:0.46f green:0.51f blue:0.57f alpha:1.0f] setFill];
    CGContextFillRect(ctx, CGRectMake(0.0f, height - 1.0f, 4.0f, 1.0f));

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

UIImage *TC6GlossyDarkButtonImage(CGSize size, BOOL highlighted) {
    UIGraphicsBeginImageContextWithOptions(size, NO, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect r = CGRectInset(CGRectMake(0.0f, 0.0f, size.width, size.height), 0.5f, 0.5f);
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:6.0f];

    CGContextSaveGState(ctx);
    [p addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat hi = highlighted ? 0.14f : 0.0f;
    CGFloat comps[16] = {
        0.34f + hi, 0.34f + hi, 0.36f + hi, 1.0f,
        0.20f + hi, 0.20f + hi, 0.22f + hi, 1.0f,
        0.10f + hi, 0.10f + hi, 0.11f + hi, 1.0f,
        0.16f + hi, 0.16f + hi, 0.18f + hi, 1.0f
    };
    CGFloat locs[4] = { 0.0f, 0.49f, 0.51f, 1.0f };
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 4);
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, size.height), 0);
    CGGradientRelease(g);
    CGColorSpaceRelease(cs);
    CGContextRestoreGState(ctx);

    [[UIColor colorWithWhite:1.0f alpha:0.22f] setStroke];
    p.lineWidth = 1.0f;
    [p stroke];

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

UIImage *TC6GlossyCircleButtonImage(CGFloat diameter) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter), NO, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect r = CGRectInset(CGRectMake(0.0f, 0.0f, diameter, diameter), 1.0f, 1.0f);
    UIBezierPath *circle = [UIBezierPath bezierPathWithOvalInRect:r];

    CGContextSaveGState(ctx);
    [circle addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[12] = {
        0.24f, 0.24f, 0.26f, 0.72f,
        0.10f, 0.10f, 0.12f, 0.62f,
        0.04f, 0.04f, 0.06f, 0.72f
    };
    CGFloat locs[3] = { 0.0f, 0.50f, 1.0f };
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 3);
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, diameter), 0);
    CGGradientRelease(g);

    // Classic iOS 6 glossy top dome reflection
    CGFloat shineComps[8] = { 1.0f, 1.0f, 1.0f, 0.34f,  1.0f, 1.0f, 1.0f, 0.04f };
    CGGradientRef sg = CGGradientCreateWithColorComponents(cs, shineComps, NULL, 2);
    CGContextClipToRect(ctx, CGRectMake(0.0f, 0.0f, diameter, diameter * 0.48f));
    CGContextDrawLinearGradient(ctx, sg, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, diameter * 0.48f), 0);
    CGGradientRelease(sg);
    CGColorSpaceRelease(cs);
    CGContextRestoreGState(ctx);

    [[UIColor colorWithWhite:1.0f alpha:0.46f] setStroke];
    circle.lineWidth = 1.0f;
    [circle stroke];

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

UIColor *TC6PinstripeBackgroundColor(void) {
    static UIColor *sPin = nil;
    if (sPin) return sPin;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(7.0f, 7.0f), YES, 1.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor colorWithRed:0.79f green:0.82f blue:0.86f alpha:1.0f] setFill];
    CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, 7.0f, 7.0f));
    [[UIColor colorWithRed:0.75f green:0.78f blue:0.82f alpha:1.0f] setFill];
    CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, 2.0f, 7.0f));
    UIImage *tile = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    sPin = [UIColor colorWithPatternImage:tile];
    return sPin;
}

static void TC6BuildTabPath(CGContextRef ctx, TC6TabIcon icon) {
    switch (icon) {
        case TC6TabIconForYou: {
            // Rounded play square with cut-out triangle (exact Screenshot 1!)
            UIBezierPath *box = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3.0f, 3.0f, 18.0f, 18.0f) cornerRadius:4.2f];
            CGContextAddPath(ctx, box.CGPath);
            CGContextMoveToPoint(ctx, 9.5f, 7.5f);
            CGContextAddLineToPoint(ctx, 9.5f, 16.5f);
            CGContextAddLineToPoint(ctx, 16.8f, 12.0f);
            CGContextClosePath(ctx);
            break;
        }
        case TC6TabIconDiscover: {
            // Thick classic magnifying glass
            CGContextSetLineWidth(ctx, 2.5f);
            CGContextSetLineCap(ctx, kCGLineCapRound);
            CGContextStrokeEllipseInRect(ctx, CGRectMake(3.8f, 3.8f, 12.4f, 12.4f));
            CGContextMoveToPoint(ctx, 14.6f, 14.6f);
            CGContextAddLineToPoint(ctx, 20.5f, 20.5f);
            CGContextStrokePath(ctx);
            break;
        }
        case TC6TabIconInbox: {
            // Speech bubble (exact Screenshot 1!)
            UIBezierPath *b = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3.0f, 4.0f, 18.0f, 13.0f) cornerRadius:4.0f];
            CGContextAddPath(ctx, b.CGPath);
            CGContextMoveToPoint(ctx, 7.0f, 16.5f);
            CGContextAddLineToPoint(ctx, 5.5f, 21.0f);
            CGContextAddLineToPoint(ctx, 12.0f, 16.5f);
            CGContextClosePath(ctx);
            break;
        }
        case TC6TabIconFavorites: {
            // Classic filled heart
            CGContextMoveToPoint(ctx, 12.0f, 20.4f);
            CGContextAddCurveToPoint(ctx, 3.5f, 14.4f, 2.5f, 7.8f, 6.8f, 5.2f);
            CGContextAddCurveToPoint(ctx, 9.3f, 3.7f, 11.4f, 5.2f, 12.0f, 7.0f);
            CGContextAddCurveToPoint(ctx, 12.6f, 5.2f, 14.7f, 3.7f, 17.2f, 5.2f);
            CGContextAddCurveToPoint(ctx, 21.5f, 7.8f, 20.5f, 14.4f, 12.0f, 20.4f);
            CGContextClosePath(ctx);
            break;
        }
        case TC6TabIconSettings: {
            // 3 horizontal slider bars with knobs (exact Screenshot 1!)
            CGContextSetLineWidth(ctx, 2.2f);
            CGContextSetLineCap(ctx, kCGLineCapRound);
            CGContextMoveToPoint(ctx, 3.5f, 6.5f);  CGContextAddLineToPoint(ctx, 20.5f, 6.5f);
            CGContextMoveToPoint(ctx, 3.5f, 12.0f); CGContextAddLineToPoint(ctx, 20.5f, 12.0f);
            CGContextMoveToPoint(ctx, 3.5f, 17.5f); CGContextAddLineToPoint(ctx, 20.5f, 17.5f);
            CGContextStrokePath(ctx);
            CGContextFillEllipseInRect(ctx, CGRectMake(6.5f, 4.0f, 5.0f, 5.0f));
            CGContextFillEllipseInRect(ctx, CGRectMake(12.5f, 9.5f, 5.0f, 5.0f));
            CGContextFillEllipseInRect(ctx, CGRectMake(7.5f, 15.0f, 5.0f, 5.0f));
            break;
        }
    }
}

UIImage *TC6DrawTabIcon(TC6TabIcon icon, CGFloat size, BOOL selected) {
    // Render crisp white mask first
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, [UIScreen mainScreen].scale);
    CGContextRef mctx = UIGraphicsGetCurrentContext();
    CGContextScaleCTM(mctx, size / 24.0f, size / 24.0f);
    [[UIColor whiteColor] setFill];
    [[UIColor whiteColor] setStroke];
    TC6BuildTabPath(mctx, icon);
    if (icon == TC6TabIconForYou) {
        CGContextEOFillPath(mctx);
    } else if (icon == TC6TabIconInbox || icon == TC6TabIconFavorites) {
        CGContextFillPath(mctx);
    }
    UIImage *maskImg = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    // Fill mask with classic iOS 6 vibrant blue gloss gradient (selected) or metallic silver (inactive)
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextTranslateCTM(ctx, 0.0f, size);
    CGContextScaleCTM(ctx, 1.0f, -1.0f);
    CGContextClipToMask(ctx, CGRectMake(0.0f, 0.0f, size, size), maskImg.CGImage);

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat selComps[8] = {
        0.10f, 0.45f, 0.96f, 1.0f, // bottom deep iOS 6 blue
        0.56f, 0.87f, 1.00f, 1.0f  // top glowing sky cyan
    };
    CGFloat offComps[8] = {
        0.40f, 0.40f, 0.42f, 1.0f,
        0.64f, 0.64f, 0.66f, 1.0f
    };
    CGGradientRef grad = CGGradientCreateWithColorComponents(cs, selected ? selComps : offComps, NULL, 2);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, size), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    UIImage *finalImg = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return finalImg;
}

UIImage *TC6DrawGlyph(TC6Glyph glyph, CGFloat size, UIColor *color) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, [UIScreen mainScreen].scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextScaleCTM(ctx, size / 24.0f, size / 24.0f);
    UIColor *ink = color ? color : [UIColor whiteColor];
    [ink setFill];
    [ink setStroke];
    CGContextSetLineWidth(ctx, 2.2f);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    switch (glyph) {
        case TC6GlyphSearch:
            CGContextStrokeEllipseInRect(ctx, CGRectMake(4.0f, 4.0f, 11.5f, 11.5f));
            CGContextMoveToPoint(ctx, 14.2f, 14.2f);
            CGContextAddLineToPoint(ctx, 20.0f, 20.0f);
            CGContextStrokePath(ctx);
            break;
        case TC6GlyphRefresh:
            CGContextAddArc(ctx, 12.0f, 12.0f, 7.5f, -0.55f, 4.70f, 0);
            CGContextStrokePath(ctx);
            CGContextMoveToPoint(ctx, 16.5f, 4.5f);
            CGContextAddLineToPoint(ctx, 19.6f, 7.6f);
            CGContextAddLineToPoint(ctx, 15.2f, 8.8f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            break;
        case TC6GlyphSoundOn:
            CGContextMoveToPoint(ctx, 3.5f, 9.2f);
            CGContextAddLineToPoint(ctx, 7.8f, 9.2f);
            CGContextAddLineToPoint(ctx, 12.8f, 5.2f);
            CGContextAddLineToPoint(ctx, 12.8f, 18.8f);
            CGContextAddLineToPoint(ctx, 7.8f, 14.8f);
            CGContextAddLineToPoint(ctx, 3.5f, 14.8f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            CGContextSetLineWidth(ctx, 1.9f);
            CGContextAddArc(ctx, 13.5f, 12.0f, 3.5f, -0.75f, 0.75f, 0);
            CGContextStrokePath(ctx);
            CGContextAddArc(ctx, 13.5f, 12.0f, 6.4f, -0.82f, 0.82f, 0);
            CGContextStrokePath(ctx);
            break;
        case TC6GlyphSoundOff:
            CGContextMoveToPoint(ctx, 3.5f, 9.2f);
            CGContextAddLineToPoint(ctx, 7.8f, 9.2f);
            CGContextAddLineToPoint(ctx, 12.8f, 5.2f);
            CGContextAddLineToPoint(ctx, 12.8f, 18.8f);
            CGContextAddLineToPoint(ctx, 7.8f, 14.8f);
            CGContextAddLineToPoint(ctx, 3.5f, 14.8f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            CGContextMoveToPoint(ctx, 15.5f, 9.0f);
            CGContextAddLineToPoint(ctx, 20.5f, 15.0f);
            CGContextMoveToPoint(ctx, 20.5f, 9.0f);
            CGContextAddLineToPoint(ctx, 15.5f, 15.0f);
            CGContextStrokePath(ctx);
            break;
        case TC6GlyphHeart:
            CGContextMoveToPoint(ctx, 12.0f, 20.2f);
            CGContextAddCurveToPoint(ctx, 3.5f, 14.4f, 2.5f, 7.8f, 6.8f, 5.2f);
            CGContextAddCurveToPoint(ctx, 9.3f, 3.7f, 11.4f, 5.2f, 12.0f, 7.0f);
            CGContextAddCurveToPoint(ctx, 12.6f, 5.2f, 14.7f, 3.7f, 17.2f, 5.2f);
            CGContextAddCurveToPoint(ctx, 21.5f, 7.8f, 20.5f, 14.4f, 12.0f, 20.2f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            break;
        case TC6GlyphComment: {
            UIBezierPath *b = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3.5f, 4.5f, 17.0f, 12.2f) cornerRadius:3.8f];
            CGContextAddPath(ctx, b.CGPath);
            CGContextMoveToPoint(ctx, 7.2f, 16.2f);
            CGContextAddLineToPoint(ctx, 6.0f, 20.4f);
            CGContextAddLineToPoint(ctx, 11.6f, 16.2f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            break;
        }
        case TC6GlyphShare:
            // Bold up-right share arrow (exact Screenshot 1!)
            CGContextSetLineWidth(ctx, 2.8f);
            CGContextMoveToPoint(ctx, 6.5f, 17.5f);
            CGContextAddLineToPoint(ctx, 17.2f, 6.8f);
            CGContextMoveToPoint(ctx, 9.5f, 6.8f);
            CGContextAddLineToPoint(ctx, 17.2f, 6.8f);
            CGContextAddLineToPoint(ctx, 17.2f, 14.5f);
            CGContextStrokePath(ctx);
            break;
        case TC6GlyphPlay:
            CGContextMoveToPoint(ctx, 6.5f, 4.5f);
            CGContextAddLineToPoint(ctx, 6.5f, 19.5f);
            CGContextAddLineToPoint(ctx, 19.5f, 12.0f);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            break;
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

UIImage *TC6FallbackAvatarImage(NSString *name, CGFloat size) {
    NSString *s = (name.length > 0) ? [[name substringToIndex:1] uppercaseString] : @"T";
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, [UIScreen mainScreen].scale);
    UIBezierPath *c = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0.0f, 0.0f, size, size)];
    [[UIColor colorWithRed:0.20f green:0.46f blue:0.78f alpha:1.0f] setFill];
    [c fill];
    UIFont *f = [UIFont boldSystemFontOfSize:roundf(size * 0.46f)];
    [[UIColor whiteColor] setFill];
    CGSize ts = [s sizeWithFont:f];
    [s drawInRect:CGRectMake(0.0f, (size - ts.height) * 0.5f, size, ts.height)
         withFont:f
    lineBreakMode:NSLineBreakByClipping
        alignment:NSTextAlignmentCenter];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

NSString *TC6FormatCount(double count) {
    if (count < 0.5) return @"0";
    if (count >= 1000000.0) return [NSString stringWithFormat:@"%.1fM", count / 1000000.0];
    if (count >= 1000.0) return [NSString stringWithFormat:@"%.1fK", count / 1000.0];
    return [NSString stringWithFormat:@"%.0f", count];
}
