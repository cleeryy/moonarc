//
//  UIComputerView.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/22/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import <UIKit/UIKit.h>
#import "TemporaryHost.h"

@protocol HostCallback <NSObject>

- (void) hostClicked:(TemporaryHost*)host view:(UIView*)view;
- (void) hostLongClicked:(TemporaryHost*)host view:(UIView*)view;
- (void) addHostClicked;
- (void) hostTogglePin:(TemporaryHost*)host;
#if !TARGET_OS_TV
@optional
- (UIContextMenuConfiguration*) contextMenuForHost:(TemporaryHost*)host;
#endif
@end

#if !TARGET_OS_TV
typedef NS_ENUM(NSInteger, UIComputerViewGroupPosition) {
    UIComputerViewGroupPositionSingle = 0,
    UIComputerViewGroupPositionTop,
    UIComputerViewGroupPositionMiddle,
    UIComputerViewGroupPositionBottom,
};
#endif

#if !TARGET_OS_TV
@interface UIComputerView : UIButton <UIContextMenuInteractionDelegate>
#else
@interface UIComputerView : UIButton
#endif

- (id) initWithComputer:(TemporaryHost*)host andCallback:(id<HostCallback>)callback;
- (id) initForAddWithCallback:(id<HostCallback>)callback;
- (void) setFocusHighlighted:(BOOL)focused;
- (void) applyThemeAppearance;

- (TemporaryHost*)host;
- (void)refreshCard;
- (UIButton*)wakeButton;
- (UIButton*)addressButton;
- (UILabel*)statusTextLabel;
- (UILabel*)nameLabel;
- (UILabel*)latencyBadgeLabel;
- (UILabel*)lastAccessLabel;
- (UILabel*)statsLabel;
- (UIColor*)hostAccentColor;
- (NSString*)detailsText;
- (UIImageView*)pinIndicator;
- (UILabel*)iconEmojiLabel;
- (UIImageView*)hostIconView;
- (UIView*)iconBadgeView;
- (UIImageView*)statusDotView;
- (BOOL)isCleanCard;
#if !TARGET_OS_TV
- (void)setDefaultHost:(BOOL)isDefault;
- (UILabel*)defaultBadgeLabel;
- (void)setGroupPosition:(UIComputerViewGroupPosition)position;
- (CGFloat)heightForWidth:(CGFloat)width contentSizeCategory:(UIContentSizeCategory)category;
+ (CGFloat)preferredCardHeightForLandscape:(BOOL)landscape contentSizeCategory:(UIContentSizeCategory)category;
+ (CGFloat)preferredAddCardHeightForContentSizeCategory:(UIContentSizeCategory)category;
#endif

@end
