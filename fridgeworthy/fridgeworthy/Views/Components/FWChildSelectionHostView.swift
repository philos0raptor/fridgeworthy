import SwiftUI
import UIKit
import reactnativeartworkbrownfield

/// Hosts one React Native selector row so its checkmark and sibling layout animate together.
struct FWChildSelectionHostView: UIViewControllerRepresentable {
    @Environment(\.colorScheme) private var colorScheme

    enum Layout: String {
        case rail
        case compact
        case grid
    }

    let children: [Child]
    let selectedChildID: UUID?
    var includesAll = false
    var includesAddChild = false
    var usesChildColors = false
    var orderedChildIDs: [UUID]?
    var layout: Layout = .rail
    var horizontalInset: CGFloat = 0
    var disabled = false
    let onSelect: (UUID?) -> Void
    var onAddChild: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> UIViewController {
        context.coordinator.configure(
            props: props(sessionID: context.coordinator.sessionID),
            validChildIDs: Set(children.map(\.id)),
            includesAll: includesAll,
            onSelect: onSelect,
            onAddChild: onAddChild,
            sendUpdate: false
        )
        let controller = ReactNativeViewController(initialProps: context.coordinator.props)
        controller.loadViewIfNeeded()
        controller.view.backgroundColor = .clear
        controller.view.isOpaque = false
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        context.coordinator.configure(
            props: props(sessionID: context.coordinator.sessionID),
            validChildIDs: Set(children.map(\.id)),
            includesAll: includesAll,
            onSelect: onSelect,
            onAddChild: onAddChild,
            sendUpdate: true
        )
    }

    static func dismantleUIViewController(_ controller: UIViewController, coordinator: Coordinator) {
        coordinator.stop()
    }

    private func props(sessionID: String) -> [String: Any] {
        let order = orderedChildIDs ?? children.map(\.id)
        var choices: [[String: String]] = []
        if includesAll {
            choices.append(["id": "all", "name": "All", "color": "#EAC8A9"])
        }
        choices += children.map { child in
            let tint = usesChildColors
                ? FW.Color.childColor(id: child.id, orderedChildIDs: order, customIndex: child.colorIndex)
                : FW.Color.accent
            return [
                "id": child.id.uuidString,
                "name": child.name,
                "color": hexString(tint),
            ]
        }
        return [
            "mode": "children",
            "sessionID": sessionID,
            "choices": choices,
            "selectedID": selectedChildID?.uuidString ?? (includesAll ? "all" : ""),
            "layout": layout.rawValue,
            "horizontalInset": horizontalInset,
            "showsAddChild": includesAddChild,
            "disabled": disabled,
            "fontStyle": UserDefaults.standard.string(forKey: "memoryFont") ?? "rounded",
            "inkColor": hexString(FW.Color.onboardingInk),
        ]
    }

    private func hexString(_ color: Color) -> String {
        let appearance: UIUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: appearance))
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return "#756A91"
        }
        return String(
            format: "#%02X%02X%02X",
            Int((red * 255).rounded()),
            Int((green * 255).rounded()),
            Int((blue * 255).rounded())
        )
    }

    final class Coordinator {
        let sessionID = UUID().uuidString
        private(set) var props: [String: Any] = [:]
        private var signature = ""
        private var validChildIDs: Set<UUID> = []
        private var includesAll = false
        private var onSelect: ((UUID?) -> Void)?
        private var onAddChild: (() -> Void)?
        private var listenerID: String?

        init() {
            listenerID = BrownfieldMessaging.addListener { [weak self] message in
                guard let self,
                      message["sessionID"] as? String == self.sessionID,
                      let type = message["type"] as? String else { return }
                Task { @MainActor in
                    switch type {
                    case "childSelection:ready":
                        self.sendCurrentProps()
                    case "childSelection:select":
                        guard let rawID = message["childID"] as? String else { return }
                        if rawID == "all", self.includesAll {
                            self.onSelect?(nil)
                        } else if let id = UUID(uuidString: rawID), self.validChildIDs.contains(id) {
                            self.onSelect?(id)
                        }
                    case "childSelection:add":
                        self.onAddChild?()
                    default:
                        break
                    }
                }
            }
        }

        func configure(
            props: [String: Any],
            validChildIDs: Set<UUID>,
            includesAll: Bool,
            onSelect: @escaping (UUID?) -> Void,
            onAddChild: (() -> Void)?,
            sendUpdate: Bool
        ) {
            self.props = props
            self.validChildIDs = validChildIDs
            self.includesAll = includesAll
            self.onSelect = onSelect
            self.onAddChild = onAddChild
            guard sendUpdate,
                  let data = try? JSONSerialization.data(withJSONObject: props, options: [.sortedKeys]),
                  let newSignature = String(data: data, encoding: .utf8),
                  newSignature != signature else { return }
            signature = newSignature
            sendCurrentProps()
        }

        private func sendCurrentProps() {
            BrownfieldMessaging.sendMessage(props.merging(["type": "childSelection:update"]) { _, new in new })
        }

        func stop() {
            guard let listenerID else { return }
            BrownfieldMessaging.removeListener(id: listenerID)
            self.listenerID = nil
        }

        deinit { stop() }
    }
}
