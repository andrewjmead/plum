import PlumCore
import UIKit

/// The row of buttons shown while a note is being edited, just above the keyboard. The Mac app
/// has a keyboard shortcut for each of these; a phone has no keys to press, so they are
/// buttons here. Italic and underline are left to the Format items of iOS's own edit menu.
///
/// It is part of the screen and not the keyboard's accessory view: iOS reports where the
/// keyboard is differently when an accessory is attached and a hardware keyboard is in use,
/// and the dock above has to know.
final class FormatBar: UIView {
    static let height: CGFloat = 46

    enum Action {
        case style(TextStyleFlags)
        /// The list button was tapped: turn its kind of list on or off.
        case toggleList(ListKind)
        /// A kind of list was picked from the menu the list button shows when held.
        case pickList(ListKind)
        case link
        case undo
        case redo
        case hideKeyboard
    }

    var onAction: ((Action) -> Void)?

    /// The kind of list a tap on the list button makes. Holding the button offers the other.
    var listKind: ListKind = .numbered {
        didSet {
            guard listKind != oldValue else { return }
            showListKind()
        }
    }

    private var styleButtons: [(flag: TextStyleFlags, button: UIButton)] = []
    private var listButton: UIButton!
    private var undoButton: UIButton!
    private var redoButton: UIButton!

    init() {
        super.init(frame: .zero)
        clipsToBounds = true

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false

        let styles: [(TextStyleFlags, String, String)] = [
            (.heading, "textformat.size", "Heading"),
            (.bold, "bold", "Bold")
        ]
        for (flag, symbol, name) in styles {
            let button = makeButton(symbol: symbol, name: name) { .style(flag) }
            styleButtons.append((flag, button))
            stack.addArrangedSubview(button)
        }

        listButton = makeButton(symbol: listKind.symbolName, name: listKind.name) { [weak self] in
            .toggleList(self?.listKind ?? .numbered)
        }
        listButton.accessibilityHint = "Hold to choose the kind of list."
        showListKind()
        stack.addArrangedSubview(listButton)

        stack.addArrangedSubview(makeButton(symbol: "link", name: "Link") { .link })

        undoButton = makeButton(symbol: "arrow.uturn.backward", name: "Undo") { .undo }
        redoButton = makeButton(symbol: "arrow.uturn.forward", name: "Redo") { .redo }
        stack.addArrangedSubview(undoButton)
        stack.addArrangedSubview(redoButton)
        showUndo(canUndo: false, canRedo: false)

        stack.addArrangedSubview(makeButton(symbol: "keyboard.chevron.compact.down", name: "Hide Keyboard") { .hideKeyboard })

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -6),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            stack.heightAnchor.constraint(equalToConstant: Self.height - 4)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Lights the buttons of the styles the next typed character will take, and the list
    /// button when `list`, the kind of list the selected lines are items of, is its kind.
    func show(_ styles: TextStyleFlags, list: ListKind?) {
        for (flag, button) in styleButtons where button.isSelected != styles.contains(flag) {
            button.isSelected = styles.contains(flag)
        }
        if listButton.isSelected != (list == listKind) {
            listButton.isSelected = list == listKind
        }
    }

    /// Dims Undo and Redo when there is nothing for them to do.
    func showUndo(canUndo: Bool, canRedo: Bool) {
        if undoButton.isEnabled != canUndo {
            undoButton.isEnabled = canUndo
        }
        if redoButton.isEnabled != canRedo {
            redoButton.isEnabled = canRedo
        }
    }

    /// Gives the list button the symbol of its kind, and its menu a tick on that kind.
    private func showListKind() {
        listButton.configuration?.image = UIImage(systemName: listKind.symbolName)
        listButton.accessibilityLabel = listKind.name
        listButton.menu = UIMenu(children: ListKind.allCases.map { kind in
            UIAction(
                title: kind.name,
                image: UIImage(systemName: kind.symbolName),
                state: kind == listKind ? .on : .off
            ) { [weak self] _ in
                self?.listKind = kind
                self?.onAction?(.pickList(kind))
            }
        })
    }

    /// `action` is asked for at each tap, as the list button's depends on its kind then.
    private func makeButton(symbol: String, name: String, action: @escaping () -> Action) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: symbol)
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        configuration.background.cornerRadius = 9
        configuration.background.backgroundInsets = NSDirectionalEdgeInsets(top: 3, leading: 4, bottom: 3, trailing: 4)

        let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
            self?.onAction?(action())
        })
        button.accessibilityLabel = name
        button.configurationUpdateHandler = { button in
            var configuration = button.configuration
            if button.isEnabled {
                configuration?.baseForegroundColor = button.isSelected ? button.tintColor : .label
            } else {
                configuration?.baseForegroundColor = .tertiaryLabel
            }
            configuration?.background.backgroundColor = button.isSelected ? button.tintColor.withAlphaComponent(0.18) : .clear
            button.configuration = configuration
        }
        return button
    }
}
