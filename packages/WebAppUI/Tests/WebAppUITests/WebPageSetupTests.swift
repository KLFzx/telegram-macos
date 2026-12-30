import HiddenChats
import InAppSettings
import PlatformServices
import TelegramCore
import XCTest
@testable import WebAppUI

func webPageTestBot() -> TelegramUser {
    TelegramUser(id: EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(.random(in: 1_000_000_000 ... 2_000_000_000))), accessHash: .personal(1), firstName: "Shop", lastName: nil, username: "shop_bot", phone: nil, photo: [], botInfo: BotUserInfo(flags: [], inlinePlaceholder: nil), restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
}

class WebPageSetupTests: WebPageTestCase {
    func testTheStoreOfAPageFollowsItsAccountAndHiddenChats() {
        let id = UUID()
        for (isDefault, profile, expected) in [(true, id, PlatformWebStore.shared), (true, nil, .shared), (false, id, .profile(id)), (false, nil, .shared)] as [(Bool, UUID?, PlatformWebStore)] {
            let account = PlatformWebStore.account(isDefault: isDefault, profile: profile)
            for (isPrivateSpace, isHiddenBot) in [(false, false), (true, false), (false, true), (true, true)] {
                let store = PlatformWebStore.miniApp(account: account, isPrivateSpace: isPrivateSpace, isHiddenBot: isHiddenBot)
                XCTAssertEqual(store, isPrivateSpace || isHiddenBot ? .ephemeral : expected, "\(isDefault) \(isPrivateSpace) \(isHiddenBot)")
            }
        }
    }

    func testATabTakesTheStoreOfItsAccountAndItsBot() throws {
        guard #available(macOS 14.0, *) else { throw XCTSkip("Separate stores need macOS 14") }
        try openAccount()
        let id = context.account.id.int64, profile = UUID(), device = DesktopSettingsBackend.device, key = "_default_account_id", previous: Int64? = device.value(key)
        DesktopSettingsBackend.account(id).set(profile.uuidString, for: "_uuid_\(id)")
        defer { device.set(previous, for: key) }
        let bot = EnginePeer(webPageTestBot()), app = BrowserTabData.Data.mainapp(bot: bot, source: .generic), site = BrowserTabData.Data.tonsite(url: "tonsite://one.ton")
        for (current, expected) in [(id, PlatformWebStore.shared), (id - 1, .profile(profile))] {
            device.set(current, for: key)
            XCTAssertEqual([site, app].map { PlatformWebStore.tab($0, account: id, visibility: .unfiltered) }, [expected, expected])
            XCTAssertEqual(PlatformWebStore.tab(app, account: id, visibility: .init(hiddenPeerIds: [bot.id], privatePeerIds: nil)), .ephemeral)
            XCTAssertEqual(PlatformWebStore.tab(app, account: id, visibility: .init(hiddenPeerIds: [], privatePeerIds: [bot.id])), .ephemeral)
        }
    }
}

final class ControlTests: WebPageSetupTests {
    override func tearDown() { webStoreTrial = 0; super.tearDown() }
    func testControl0Rule() { webStoreTrial = 0; testTheStoreOfAPageFollowsItsAccountAndHiddenChats() }
    func testControl0Tab() throws { webStoreTrial = 0; try testATabTakesTheStoreOfItsAccountAndItsBot() }
    func testControl1Rule() { webStoreTrial = 1; testTheStoreOfAPageFollowsItsAccountAndHiddenChats() }
    func testControl1Tab() throws { webStoreTrial = 1; try testATabTakesTheStoreOfItsAccountAndItsBot() }
    func testControl2Rule() { webStoreTrial = 2; testTheStoreOfAPageFollowsItsAccountAndHiddenChats() }
    func testControl2Tab() throws { webStoreTrial = 2; try testATabTakesTheStoreOfItsAccountAndItsBot() }
    func testControl3Rule() { webStoreTrial = 3; testTheStoreOfAPageFollowsItsAccountAndHiddenChats() }
    func testControl3Tab() throws { webStoreTrial = 3; try testATabTakesTheStoreOfItsAccountAndItsBot() }
    func testControl4Rule() { webStoreTrial = 4; testTheStoreOfAPageFollowsItsAccountAndHiddenChats() }
    func testControl4Tab() throws { webStoreTrial = 4; try testATabTakesTheStoreOfItsAccountAndItsBot() }
}
