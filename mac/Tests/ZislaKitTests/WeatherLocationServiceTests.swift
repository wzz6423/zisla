import CoreLocation
import Foundation
import os
import Testing

@testable import ZislaCore
@testable import ZislaKit

private struct StubGeocoder: PlaceGeocoding {
    var geocodeResult: Result<[GeocodedPlace], Error> = .success([])
    var reverseResult: Result<[GeocodedPlace], Error> = .success([])

    func geocode(_ query: String) async throws -> [GeocodedPlace] {
        try geocodeResult.get()
    }

    func reverseGeocode(latitude: Double, longitude: Double) async throws -> [GeocodedPlace] {
        try reverseResult.get()
    }
}
private struct StubLocationProvider: CurrentLocationProviding {
    var result: Result<GeoCoordinate, Error>

    func requestOnce() async throws -> GeoCoordinate {
        try result.get()
    }
}

private enum ReverseGeocodingFailure: CaseIterable, Sendable {
    case coreLocationNetwork
    case wrappedNetwork

    var error: any Error {
        switch self {
        case .coreLocationNetwork:
            NSError(domain: kCLErrorDomain, code: 2)
        case .wrappedNetwork:
            WeatherLocationError.geocodingFailed("network unavailable")
        }
    }
}

private enum ReverseGeocodingCancellation: CaseIterable, Sendable {
    case task
    case url

    var error: any Error {
        switch self {
        case .task: CancellationError()
        case .url: URLError(.cancelled)
        }
    }
}

private actor SequencedReverseGeocoder: PlaceGeocoding {
    private var outcomes: [Result<[GeocodedPlace], Error>]

    init(outcomes: [Result<[GeocodedPlace], Error>]) {
        self.outcomes = outcomes
    }

    func geocode(_ query: String) async throws -> [GeocodedPlace] { [] }

    func reverseGeocode(latitude: Double, longitude: Double) async throws -> [GeocodedPlace] {
        try outcomes.removeFirst().get()
    }
}

private actor SuspendedReverseGeocoder: PlaceGeocoding {
    private var reverseContinuation: CheckedContinuation<[GeocodedPlace], Error>?
    private var startContinuation: CheckedContinuation<Void, Never>?
    private var hasStarted = false

    func geocode(_ query: String) async throws -> [GeocodedPlace] { [] }

    func reverseGeocode(latitude: Double, longitude: Double) async throws -> [GeocodedPlace] {
        hasStarted = true
        startContinuation?.resume()
        startContinuation = nil
        return try await withCheckedThrowingContinuation { reverseContinuation = $0 }
    }

    func waitUntilReverseStarts() async {
        guard !hasStarted else { return }
        await withCheckedContinuation { startContinuation = $0 }
    }

    func finishReverseGeocoding(with outcome: Result<[GeocodedPlace], Error>) {
        let continuation = reverseContinuation
        reverseContinuation = nil
        continuation?.resume(with: outcome)
    }
}

private func makeService(
    geocoder: StubGeocoder = StubGeocoder(),
    provider: StubLocationProvider = StubLocationProvider(
        result: .success(GeoCoordinate(latitude: 0, longitude: 0))
    )
) -> WeatherLocationService {
    WeatherLocationService(geocoder: geocoder, locationProvider: provider)
}
struct WeatherLocationServiceTests {
    @Test
    func emptyQueryThrowsLocalizedError() async {
        let service = makeService()
        do {
            _ = try await service.search("   ")
            Issue.record("空查询应抛错")
        } catch {
            #expect((error as? WeatherLocationError) == .emptyQuery)
            #expect(error.localizedDescription == "请输入要查询的地区名称")
        }
    }

    @Test
    func searchWithoutMatchThrowsNoResults() async {
        let service = makeService(geocoder: StubGeocoder(geocodeResult: .success([])))
        do {
            _ = try await service.search("不存在的地方")
            Issue.record("无结果应抛错")
        } catch {
            #expect((error as? WeatherLocationError) == .noResults)
        }
    }

    @Test
    func searchReturnsCoordinateAndDisplayName() async throws {
        let place = GeocodedPlace(
            latitude: 31.2304,
            longitude: 121.4737,
            locality: "上海市",
            administrativeArea: "上海市",
            isoCountryCode: "CN"
        )
        let service = makeService(geocoder: StubGeocoder(geocodeResult: .success([place])))

        let result = try await service.search("上海")

        #expect(result.latitude == 31.2304)
        #expect(result.longitude == 121.4737)
        #expect(result.displayName == "上海市")
        #expect(result.isoCountryCode == "CN")
    }

    @Test
    func currentLocationReverseGeocodesCoordinate() async throws {
        let place = GeocodedPlace(
            latitude: 0,
            longitude: 0,
            locality: "海淀区",
            administrativeArea: "北京市",
            isoCountryCode: "CN"
        )
        let service = makeService(
            geocoder: StubGeocoder(reverseResult: .success([place])),
            provider: StubLocationProvider(
                result: .success(GeoCoordinate(latitude: 39.9, longitude: 116.3))
            )
        )

        let result = try await service.currentLocation()

        // Display name comes from reverse geocoding; coordinates come from location.
        #expect(result.displayName == "北京市海淀区")
        #expect(result.latitude == 39.9)
        #expect(result.longitude == 116.3)
        #expect(result.isoCountryCode == "CN")
    }

    @Test(arguments: ReverseGeocodingFailure.allCases)
    private func reverseGeocodingNetworkFailureKeepsTheCurrentCoordinate(failure: ReverseGeocodingFailure) async throws {
        let service = makeService(
            geocoder: StubGeocoder(reverseResult: .failure(failure.error)),
            provider: StubLocationProvider(result: .success(GeoCoordinate(latitude: 12.3456, longitude: 65.4321)))
        )
        let result = try await service.currentLocation()
        #expect(result.latitude == 12.3456 && result.longitude == 65.4321)
        #expect(result.displayName == "12.3456, 65.4321")
        #expect(result.isoCountryCode == nil)
    }

    @Test
    func currentLocationPropagatesLocationFailure() async {
        let service = makeService(
            provider: StubLocationProvider(result: .failure(WeatherLocationError.locationUnavailable))
        )
        do {
            _ = try await service.currentLocation()
            Issue.record("定位失败应继续上抛")
        } catch {
            #expect((error as? WeatherLocationError) == .locationUnavailable)
        }
    }

    @Test(arguments: ReverseGeocodingCancellation.allCases)
    private func reverseGeocodingCancellationPropagates(cancellation: ReverseGeocodingCancellation) async {
        let service = makeService(
            geocoder: StubGeocoder(reverseResult: .failure(cancellation.error))
        )
        do {
            _ = try await service.currentLocation()
            Issue.record("地名查询取消应继续上抛")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test
    func coreLocationGeocodingCancellationKeepsItsCancellationType() async {
        do {
            let _: [GeocodedPlace] = try await withCheckedThrowingContinuation { continuation in
                CLGeocoderPlaceGeocoder.resume(
                    continuation,
                    placemarks: nil,
                    error: NSError(domain: kCLErrorDomain, code: CLError.Code.geocodeCanceled.rawValue)
                )
            }
            Issue.record("系统取消错误必须继续表示取消")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test(arguments: [false, true])
    func cancellationWhileReverseGeocodingIsPendingDoesNotReturnTheLateCoordinate(reverseFails: Bool) async {
        let geocoder = SuspendedReverseGeocoder()
        let service = WeatherLocationService(
            geocoder: geocoder,
            locationProvider: StubLocationProvider(
                result: .success(GeoCoordinate(latitude: 12.3456, longitude: 65.4321))
            )
        )
        let task = Task { try await service.currentLocation() }
        await geocoder.waitUntilReverseStarts()
        task.cancel()
        await geocoder.finishReverseGeocoding(with: reverseFails
            ? .failure(WeatherLocationError.geocodingFailed("network unavailable")) : .success([]))
        do {
            _ = try await task.value
            Issue.record("已取消的定位请求不得返回坐标")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test
    func currentLocationRecoversAfterReverseGeocodingFailure() async throws {
        let place = GeocodedPlace(
            latitude: 12.3456,
            longitude: 65.4321,
            locality: "兰州市",
            isoCountryCode: "CN"
        )
        let service = WeatherLocationService(
            geocoder: SequencedReverseGeocoder(outcomes: [
                .failure(WeatherLocationError.geocodingFailed("network unavailable")),
                .success([place]),
            ]),
            locationProvider: StubLocationProvider(
                result: .success(GeoCoordinate(latitude: 12.3456, longitude: 65.4321))
            )
        )
        let fallback = try await service.currentLocation()
        let recovered = try await service.currentLocation()
        #expect(fallback.displayName == "12.3456, 65.4321")
        #expect(recovered.displayName == "兰州市")
        #expect(recovered.isoCountryCode == "CN")
    }

    @Test
    func currentLocationFallsBackToCoordinateStringWhenNoPlacemark() async throws {
        let service = makeService(
            geocoder: StubGeocoder(reverseResult: .success([])),
            provider: StubLocationProvider(
                result: .success(GeoCoordinate(latitude: 12.3456, longitude: 65.4321))
            )
        )

        let result = try await service.currentLocation()

        #expect(result.displayName == "12.3456, 65.4321")
        #expect(result.isoCountryCode == nil)
    }

    @Test
    func authorizationDeniedPropagates() async {
        let service = makeService(
            provider: StubLocationProvider(
                result: .failure(WeatherLocationError.authorizationDenied)
            )
        )
        do {
            _ = try await service.currentLocation()
            Issue.record("权限拒绝应抛错")
        } catch {
            #expect((error as? WeatherLocationError) == .authorizationDenied)
            #expect(error.localizedDescription == "定位权限被拒绝，请在系统设置中允许访问位置")
        }
    }

    @Test
    func geocodingFailurePropagates() async {
        let service = makeService(
            geocoder: StubGeocoder(
                geocodeResult: .failure(WeatherLocationError.geocodingFailed("网络错误"))
            )
        )
        do {
            _ = try await service.search("上海")
            Issue.record("地理编码失败应抛错")
        } catch {
            #expect((error as? WeatherLocationError) == .geocodingFailed("网络错误"))
        }
    }

    @Test
    func displayNamePrefersCityWithProvinceDisambiguation() {
        let place = GeocodedPlace(
            latitude: 1, longitude: 2,
            locality: "朝阳区",
            administrativeArea: "北京市"
        )
        #expect(place.displayName(latitude: 1, longitude: 2) == "北京市朝阳区")
    }

    @Test
    func displayNameFallsBackThroughAdminNameCountryThenCoordinate() {
        let onlyCountry = GeocodedPlace(latitude: 5, longitude: 6, country: "日本")
        #expect(onlyCountry.displayName(latitude: 5, longitude: 6) == "日本")

        let onlyName = GeocodedPlace(latitude: 7, longitude: 8, name: "富士山")
        #expect(onlyName.displayName(latitude: 7, longitude: 8) == "富士山")

        let empty = GeocodedPlace(latitude: 9.5, longitude: 10.25)
        #expect(empty.displayName(latitude: 9.5, longitude: 10.25) == "9.5000, 10.2500")
    }

    @Test
    func snapshotCarriesLocationNameAndCoordinate() {
        let snapshot = WeatherSnapshot(
            temperature: 20,
            apparentTemperature: 19,
            condition: WeatherCondition(code: 0, isDay: true),
            timezone: "Asia/Shanghai",
            fetchedAt: Date(timeIntervalSince1970: 0),
            coordinate: GeoCoordinate(latitude: 31.2, longitude: 121.4),
            locationName: "上海市"
        )

        #expect(snapshot.locationName == "上海市")
        #expect(snapshot.coordinate == GeoCoordinate(latitude: 31.2, longitude: 121.4))
    }

    @Test
    func staleLocationRequestCannotClaimReplacementCompletion() {
        var state = CurrentLocationRequestState()
        let firstToken = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let secondToken = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let firstManager = NSObject()
        let secondManager = NSObject()
        defer { withExtendedLifetime((firstManager, secondManager)) {} }
        let firstManagerIdentifier = ObjectIdentifier(firstManager)
        let secondManagerIdentifier = ObjectIdentifier(secondManager)

        state.begin(firstToken, managerIdentifier: firstManagerIdentifier)
        state.begin(secondToken, managerIdentifier: secondManagerIdentifier)
        #expect(state.token(for: firstManagerIdentifier) == nil)
        #expect(state.token(for: secondManagerIdentifier) == secondToken)
        let staleRequestClaimedCompletion = state.claimCompletion(for: firstToken)
        #expect(!staleRequestClaimedCompletion)
        #expect(state.token == secondToken)
        let currentRequestClaimedCompletion = state.claimCompletion(for: secondToken)
        #expect(currentRequestClaimedCompletion)
        #expect(state.token == nil)
    }

    @Test
    func alreadyCancelledLocationRequestFailsImmediately() async {
        let provider = await MainActor.run { CoreLocationCurrentLocationProvider() }
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let task = Task {
            for await _ in stream {}
            return try await provider.requestOnce()
        }

        task.cancel()
        continuation.finish()

        do {
            _ = try await task.value
            Issue.record("A cancelled request should fail")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test
    func overlappingGeocodeAndReverseGeocodeUseDistinctDrivers() async throws {
        let registry = await MainActor.run { FakeGeocodingDriverRegistry() }
        let geocoder = await MainActor.run {
            CLGeocoderPlaceGeocoder { registry.makeDriver() }
        }

        let reverseTask = Task {
            try await geocoder.reverseGeocode(latitude: 31.2, longitude: 121.4)
        }
        let geocodeTask = Task {
            try await geocoder.geocode("Beijing")
        }
        await registry.waitForStartedCount(2)

        let drivers = await MainActor.run { registry.drivers }
        #expect(drivers.count == 2)
        #expect(drivers[0] !== drivers[1])
        #expect(await MainActor.run { drivers.filter(\.didReverseGeocode).count } == 1)
        #expect(await MainActor.run { drivers.filter(\.didGeocode).count } == 1)

        await MainActor.run {
            for driver in drivers {
                if driver.didReverseGeocode {
                    driver.complete(error: CLError(.geocodeFoundNoResult))
                } else {
                    driver.complete(error: WeatherLocationError.geocodingFailed("forward-only"))
                }
            }
        }

        #expect(try await reverseTask.value.isEmpty)
        do {
            _ = try await geocodeTask.value
            Issue.record("Expected forward geocode result error")
        } catch {
            #expect((error as? WeatherLocationError) == .geocodingFailed("forward-only"))
        }
    }

    @Test(arguments: [false, true])
    func cancellingGeocoderRequestCancelsDriverAndIgnoresLateCompletion(isReverse: Bool) async {
        let registry = await MainActor.run { FakeGeocodingDriverRegistry() }
        let geocoder = await MainActor.run {
            CLGeocoderPlaceGeocoder { registry.makeDriver() }
        }

        let task = Task {
            if isReverse {
                try await geocoder.reverseGeocode(latitude: 39.9, longitude: 116.3)
            } else {
                try await geocoder.geocode("Shanghai")
            }
        }
        await registry.waitForStartedCount(1)

        let driver = await MainActor.run { registry.drivers[0] }
        await MainActor.run { driver.invokeCompletionOnCancel = true }
        task.cancel()

        do {
            _ = try await task.value
            Issue.record("Expected CancellationError after cancelling geocoder request")
        } catch {
            #expect(error is CancellationError)
        }

        #expect(await MainActor.run { driver.cancelCount == 1 })
        // A second late callback after cancellation must not double-resume the continuation.
        await MainActor.run { driver.complete(error: CLError(.geocodeCanceled)) }
    }

    @Test(arguments: [false, true])
    func alreadyCancelledGeocoderRequestFailsWithoutCreatingDriver(isReverse: Bool) async {
        let registry = await MainActor.run { FakeGeocodingDriverRegistry() }
        let geocoder = await MainActor.run {
            CLGeocoderPlaceGeocoder { registry.makeDriver() }
        }
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let task = Task {
            for await _ in stream {}
            if isReverse {
                return try await geocoder.reverseGeocode(latitude: 39.9, longitude: 116.3)
            }
            return try await geocoder.geocode("Hangzhou")
        }

        task.cancel()
        continuation.finish()

        do {
            _ = try await task.value
            Issue.record("Expected CancellationError for pre-cancelled geocoder request")
        } catch {
            #expect(error is CancellationError)
        }

        #expect(await MainActor.run { registry.drivers.isEmpty })
    }

    @Test
    func cancellingDuringDriverCreationSkipsStartingGeocoding() async {
        let registry = await MainActor.run { FakeGeocodingDriverRegistry() }
        let taskBox = OSAllocatedUnfairLock<Task<[GeocodedPlace], Error>?>(initialState: nil)
        let geocoder = await MainActor.run {
            CLGeocoderPlaceGeocoder {
                let driver = registry.makeDriver()
                taskBox.withLock { $0 }?.cancel()
                return driver
            }
        }
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let task = Task {
            for await _ in stream {}
            return try await geocoder.geocode("Chengdu")
        }
        taskBox.withLock { $0 = task }
        continuation.finish()

        do {
            _ = try await task.value
            Issue.record("Expected CancellationError when cancelled during driver creation")
        } catch {
            #expect(error is CancellationError)
        }

        #expect(await MainActor.run { registry.drivers.count == 1 })
        #expect(await MainActor.run { !registry.drivers[0].didGeocode })
    }
}

@MainActor
private final class FakeGeocodingDriver: GeocodingRequestDriver {
    private(set) var didGeocode = false
    private(set) var didReverseGeocode = false
    private(set) var cancelCount = 0
    var invokeCompletionOnCancel = false
    private var completionHandler: (@Sendable ([CLPlacemark]?, Error?) -> Void)?
    private let onStart: () -> Void

    init(onStart: @escaping () -> Void) {
        self.onStart = onStart
    }

    func geocodeAddressString(
        _ query: String,
        completionHandler: @escaping @Sendable ([CLPlacemark]?, Error?) -> Void
    ) {
        didGeocode = true
        self.completionHandler = completionHandler
        onStart()
    }

    func reverseGeocodeLocation(
        latitude: Double,
        longitude: Double,
        completionHandler: @escaping @Sendable ([CLPlacemark]?, Error?) -> Void
    ) {
        didReverseGeocode = true
        self.completionHandler = completionHandler
        onStart()
    }

    func cancelGeocode() {
        cancelCount += 1
        if invokeCompletionOnCancel {
            completionHandler?(nil, CLError(.geocodeCanceled))
        }
    }

    func complete(placemarks: [CLPlacemark]? = nil, error: Error? = nil) {
        completionHandler?(placemarks, error)
    }
}

@MainActor
private final class FakeGeocodingDriverRegistry {
    private(set) var drivers: [FakeGeocodingDriver] = []
    private var startedCount = 0
    private var waiters: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []

    func makeDriver() -> FakeGeocodingDriver {
        let driver = FakeGeocodingDriver { [weak self] in
            guard let self else { return }
            self.startedCount += 1
            let ready = self.waiters.filter { self.startedCount >= $0.target }
            self.waiters.removeAll { self.startedCount >= $0.target }
            for waiter in ready {
                waiter.continuation.resume()
            }
        }
        drivers.append(driver)
        return driver
    }

    func waitForStartedCount(_ target: Int) async {
        guard startedCount < target else { return }
        await withCheckedContinuation { continuation in
            waiters.append((target: target, continuation: continuation))
        }
    }
}
