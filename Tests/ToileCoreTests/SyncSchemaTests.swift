import XCTest
import SwiftData
@testable import ToileCore

/// iCloud refuses a data model with a one-way link, and the app then falls back to
/// keeping everything on one device. That happened once and went unnoticed for
/// hours, so the rule is checked here instead of discovered on a phone.
final class SyncSchemaTests: XCTestCase {

    func testEveryRelationshipHasAnInverse() {
        let schema = Schema(ToileSchema.models)
        var oneWay: [String] = []
        for entity in schema.entities {
            for relationship in entity.relationships where relationship.inverseName == nil {
                oneWay.append("\(entity.name).\(relationship.name)")
            }
        }
        XCTAssertEqual(oneWay, [], "iCloud will not sync these one-way links")
    }

    func testEveryAttributeIsOptionalOrDefaulted() {
        // CloudKit also needs every value to be optional or to have a default.
        let schema = Schema(ToileSchema.models)
        for entity in schema.entities {
            for attribute in entity.attributes where !attribute.isOptional {
                XCTAssertNotNil(attribute.defaultValue,
                                "\(entity.name).\(attribute.name) needs a default for iCloud")
            }
        }
    }
}
