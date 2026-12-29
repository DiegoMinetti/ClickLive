import XCTest

final class PersonalTests: XCTestCase {
  @MainActor func testPersonal() throws {
    let app = XCUIApplication()
    app.launch()
    let web = app.webViews.firstMatch
    XCTAssertTrue(web.buttons["Iniciar"].waitForExistence(timeout: 15))
    let name = "Ensayo-" + UUID().uuidString.prefix(6)
    let add = web.buttons.matching(NSPredicate(format: "label CONTAINS 'Nueva'")).firstMatch
    XCTAssertTrue(add.waitForExistence(timeout: 4))
    add.tap()
    let field = web.textFields["Nombre de canción"]
    XCTAssertTrue(field.waitForExistence(timeout: 3))
    field.tap()
    field.typeText(String(name))
    web.buttons["Guardar"].tap()
    let selected = web.links.matching(NSPredicate(format: "label CONTAINS %@", String(name))).firstMatch
    XCTAssertTrue(selected.waitForExistence(timeout: 5))
    let addSet = web.buttons.matching(NSPredicate(format: "label CONTAINS 'Repertorio'")).firstMatch
    addSet.tap()
    let title = web.textFields["Nombre del evento"]
    XCTAssertTrue(title.waitForExistence(timeout: 4))
    title.tap()
    title.typeText("Lista-" + name)
    // Repeated runs may leave the new song below the scrollable list.
    let search = web.searchFields.firstMatch
    if search.waitForExistence(timeout: 2) {
      search.tap()
      search.typeText(String(name))
    }
    let item = web.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Incluir " + name)).firstMatch
    if !item.waitForExistence(timeout: 3) { XCTFail(web.debugDescription); return }
    item.tap()
    let save = web.buttons["Guardar (1)"]
    if !save.waitForExistence(timeout: 2), item.exists { item.tap() }
    XCTAssertTrue(save.waitForExistence(timeout: 3))
    save.tap()
    XCTAssertTrue(web.staticTexts["Lista-" + name].waitForExistence(timeout: 4))
    app.terminate()
    app.launch()
    XCTAssertTrue(selected.waitForExistence(timeout: 8))
    XCTAssertTrue(web.staticTexts["Lista-" + name].exists)
    web.buttons["Iniciar"].tap()
    XCTAssertTrue(web.buttons["Detener"].waitForExistence(timeout: 4))
    web.buttons["Detener"].tap()
    XCTAssertTrue(web.buttons["Iniciar"].waitForExistence(timeout: 3))
  }
}
