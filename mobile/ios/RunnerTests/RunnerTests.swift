import Testing
import UIKit

struct RunnerTests {
  @Test @MainActor
  func applicationResources() throws {
    let bundle = Bundle.main
    #expect(bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String == "Картхолдер")
    let logo = try #require(UIImage(named: "LaunchImage", in: bundle, compatibleWith: nil))
    #expect(logo.size.width == 60)
    #expect(logo.size.height == 60)
  }
}
