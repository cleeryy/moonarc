//
//  MoonArcDevicesViewController.h
//  Moonlight (MoonArc fork)
//
//  A18.1 — Paired Devices & security page.
//  Native inset-grouped list of every known host (including hidden/offline):
//  rename, hide/show, certificate details and pairing revocation.
//

#import <UIKit/UIKit.h>

@class TemporaryHost;

NS_ASSUME_NONNULL_BEGIN

@interface MoonArcDevicesViewController : UITableViewController

/// Optional injected host list (previews/selftests). When nil, hosts are loaded
/// from DataManager on every appearance.
@property (nonatomic, copy, nullable) NSArray<TemporaryHost*>* providedHosts;

/// Hosts currently shown in the table, sorted by display name.
@property (nonatomic, copy, readonly) NSArray<TemporaryHost*>* displayedHosts;

- (void)reloadHosts;

/// Actions shared by the alert, action sheet, context menu and swipe actions.
/// An empty or whitespace-only name clears customName (back to the original name).
- (void)renameHost:(TemporaryHost*)host toName:(nullable NSString*)name;
- (void)revokeHost:(TemporaryHost*)host;
- (void)toggleHiddenForHost:(TemporaryHost*)host;

- (void)showRenameAlertForHost:(TemporaryHost*)host;
- (void)showRevokeConfirmationForHost:(TemporaryHost*)host;
- (void)showCertificateDetailsForHost:(TemporaryHost*)host;
/// A32 — presents the host customization editor (name, emoji or SF Symbol).
- (void)presentCustomizationForHost:(TemporaryHost*)host;

@end

NS_ASSUME_NONNULL_END
