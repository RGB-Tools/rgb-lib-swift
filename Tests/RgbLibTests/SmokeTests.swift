import Foundation
import RgbLib
import XCTest

/// Smoke test for the rgb-lib Swift bindings.
///
/// It only exercises operations that need no indexer, proxy or other service,
/// so it can run anywhere, including an iOS simulator. Its purpose is to catch
/// an rgb-lib update breaking the bindings: a native library that doesn't
/// link or load, a changed or removed API, a broken type or error conversion.
///
/// Anything requiring a regtest environment is covered by the rgb-lib test
/// suite and is out of scope here.
final class SmokeTests: XCTestCase {

    private let bitcoinNetwork = BitcoinNetwork.regtest
    private let witnessVersion = WitnessVersion.taproot
    private let backupPassword = "backup password"

    private var testDir: URL!

    override func setUpWithError() throws {
        testDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("rgb-lib-smoke-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: testDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let testDir = testDir {
            try? FileManager.default.removeItem(at: testDir)
        }
    }

    private func makeDataDir(_ name: String = "data") throws -> URL {
        let dir = testDir.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        return dir
    }

    private func walletData(_ dataDir: URL) -> WalletData {
        WalletData(
            dataDir: dataDir.path,
            bitcoinNetwork: bitcoinNetwork,
            databaseType: .sqlite,
            maxAllocationsPerUtxo: 1,
            supportedSchemas: [.nia, .uda, .cfa, .ifa, .bfa],
            allowRecklessSchemas: false,
            addressReuseVanilla: false,
            addressReuseColoredAuto: false
        )
    }

    private func singlesigKeys(_ keys: Keys) -> SinglesigKeys {
        SinglesigKeys(
            accountXpubVanilla: keys.accountXpubVanilla,
            accountXpubColored: keys.accountXpubColored,
            vanillaKeychain: nil,
            masterFingerprint: keys.masterFingerprint,
            mnemonic: keys.mnemonic,
            witnessVersion: keys.witnessVersion
        )
    }

    private func newWallet(_ dataDir: URL, _ keys: Keys) throws -> Wallet {
        try Wallet(walletData: walletData(dataDir), keys: singlesigKeys(keys))
    }

    private func newKeys() -> Keys {
        generateKeys(bitcoinNetwork: bitcoinNetwork, witnessVersion: witnessVersion)
    }

    /// The native library loads and keys can be generated.
    func testGenerateKeys() {
        let keys = newKeys()

        XCTAssertEqual(keys.mnemonic.split(separator: " ").count, 12)
        XCTAssertEqual(keys.masterFingerprint.count, 8)
        XCTAssertFalse(keys.xpub.isEmpty)
        XCTAssertFalse(keys.accountXpubVanilla.isEmpty)
        XCTAssertFalse(keys.accountXpubColored.isEmpty)
        XCTAssertNotEqual(keys.accountXpubVanilla, keys.accountXpubColored)
        XCTAssertEqual(keys.witnessVersion, witnessVersion)

        // each call gives a brand new wallet
        XCTAssertNotEqual(keys.mnemonic, newKeys().mnemonic)
    }

    /// Keys can be restored from a mnemonic, deterministically.
    func testRestoreKeys() throws {
        let keys = newKeys()

        let restored = try restoreKeys(
            bitcoinNetwork: bitcoinNetwork, mnemonic: keys.mnemonic, witnessVersion: witnessVersion)

        XCTAssertEqual(keys, restored)
    }

    /// Errors coming from the Rust side are converted to Swift errors.
    func testErrorConversion() throws {
        // error with a details field
        XCTAssertThrowsError(
            try restoreKeys(
                bitcoinNetwork: bitcoinNetwork, mnemonic: "not a valid mnemonic",
                witnessVersion: witnessVersion)
        ) { error in
            guard let error = error as? RgbLibError, case .InvalidMnemonic = error else {
                return XCTFail("unexpected error: \(error)")
            }
        }

        // error with a specific field
        let assetId = "rgb:2dkSTbr-jFhkeSZ8X-dwAiMSyLd-HhQ6gKCNM-dW9BjJVSc-5SG9dBr"
        let wallet = try newWallet(try makeDataDir(), newKeys())
        XCTAssertThrowsError(try wallet.getAssetBalance(assetId: assetId)) { error in
            guard let error = error as? RgbLibError, case let .AssetNotFound(errorAssetId) = error
            else {
                return XCTFail("unexpected error: \(error)")
            }
            XCTAssertEqual(errorAssetId, assetId)
        }
    }

    /// A wallet can be created and queried while offline.
    func testWalletCreationAndOfflineQueries() throws {
        let keys = newKeys()
        let wallet = try newWallet(try makeDataDir(), keys)

        // wallet directories
        let walletDir = wallet.getWalletDir()
        var isDirectory: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: walletDir, isDirectory: &isDirectory))
        XCTAssertTrue(isDirectory.boolValue)
        XCTAssertEqual(URL(fileURLWithPath: walletDir).lastPathComponent, keys.masterFingerprint)
        XCTAssertTrue(wallet.getMediaDir().hasPrefix(walletDir))

        // wallet data and keys round-trip
        XCTAssertEqual(wallet.getWalletData().bitcoinNetwork, bitcoinNetwork)
        XCTAssertEqual(wallet.getWalletData().maxAllocationsPerUtxo, 1)
        XCTAssertEqual(wallet.getKeys().masterFingerprint, keys.masterFingerprint)
        XCTAssertEqual(wallet.getKeys().accountXpubColored, keys.accountXpubColored)

        // descriptors
        let descriptors = wallet.getDescriptors()
        XCTAssertTrue(descriptors.colored.hasPrefix("tr("))
        XCTAssertTrue(descriptors.vanilla.hasPrefix("tr("))
        XCTAssertNotEqual(descriptors.colored, descriptors.vanilla)

        // addresses
        let address = try wallet.getAddress()
        XCTAssertTrue(address.hasPrefix("bcrt1"), "unexpected address: \(address)")
        XCTAssertNotEqual(address, try wallet.getAddress())

        // an empty wallet has no balance, no assets and no transfers
        let emptyBalance = Balance(settled: 0, future: 0, spendable: 0)
        let btcBalance = try wallet.getBtcBalance(online: nil, skipSync: true)
        XCTAssertEqual(btcBalance.vanilla, emptyBalance)
        XCTAssertEqual(btcBalance.colored, emptyBalance)
        let assets = try wallet.listAssets(filterAssetSchemas: [])
        XCTAssertEqual(assets.nia, [])
        XCTAssertEqual(assets.uda, [])
        XCTAssertEqual(assets.cfa, [])
        XCTAssertEqual(assets.ifa, [])
        XCTAssertEqual(assets.bfa, [])
        XCTAssertTrue(
            try wallet.listUnspents(online: nil, settledOnly: false, skipSync: true).isEmpty)
        XCTAssertTrue(try wallet.listTransfers(assetFilter: .anyOrNone, scope: .all).isEmpty)
        XCTAssertTrue(try wallet.listPendingVanillaTxs().isEmpty)
        XCTAssertTrue(try wallet.listTransactions(online: nil, skipSync: true).isEmpty)
    }

    /// An existing wallet can be loaded from its data directory.
    func testWalletLoading() throws {
        let dataDir = try makeDataDir()
        let keys = newKeys()
        // the wallet is released at the end of the statement, before loading
        let descriptors = try newWallet(dataDir, keys).getDescriptors()

        let wallet = try Wallet.load(
            dataDir: dataDir.path, masterFingerprint: keys.masterFingerprint,
            mnemonic: keys.mnemonic)

        XCTAssertEqual(wallet.getDescriptors(), descriptors)
        XCTAssertEqual(wallet.getKeys().masterFingerprint, keys.masterFingerprint)
    }

    /// A wallet can be backed up and the backup can be restored.
    func testWalletBackupAndRestore() throws {
        let dataDir = try makeDataDir()
        let keys = newKeys()
        let backupFile = testDir.appendingPathComponent("wallet.rgb-lib_backup")

        // the wallet is released at the end of the block, before restoring
        let descriptors: WalletDescriptors
        do {
            let wallet = try newWallet(dataDir, keys)
            // a wallet that has seen no operation has nothing to back up
            XCTAssertFalse(try wallet.backupInfo())
            descriptors = wallet.getDescriptors()
            _ = try wallet.getAddress()
            XCTAssertTrue(try wallet.backupInfo())

            try wallet.backup(backupPath: backupFile.path, password: backupPassword)
            XCTAssertFalse(try wallet.backupInfo())
        }
        let backupSize =
            try FileManager.default.attributesOfItem(atPath: backupFile.path)[.size] as? UInt64
        XCTAssertGreaterThan(backupSize ?? 0, 0)

        let restoreDir = try makeDataDir("restored")
        try restoreBackup(
            backupPath: backupFile.path, password: backupPassword, dataDir: restoreDir.path)

        let wallet = try Wallet.load(
            dataDir: restoreDir.path, masterFingerprint: keys.masterFingerprint,
            mnemonic: keys.mnemonic)
        XCTAssertEqual(wallet.getDescriptors(), descriptors)
    }
}
