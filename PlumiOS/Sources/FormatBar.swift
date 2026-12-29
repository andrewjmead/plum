import PlumCore
import UIKit

/// The row of style buttons shown while a note is being edited, just above the keyboard. The
/// Mac app has a keyboard shortcut for each of these; a phone has no keys to press, so they
/// are buttons here.
///
/// It is part of the screen and not the keyboard's accessory view: iOS reports where the
/// keyboard is differently when an accessory is attached and a hardware keyboard is in use,
/// and the dock above has to know.
final class FormatBar: UIView {
    static let height: CGFloat = 46

    enum Action {
        case style(TextStyleFlags)
        case link
        case hideKeyboard
    }

    var onAction: ((Action) -> Void)?

    private var styleButtons: [(flag: TextStyleFlags, button: UIButton)] = []

    init() {
        super.init(frame: .zero)
        clipsToBounds = true

        let styles: [(TextStyleFlags, String, String)] = [
            (.heading, "textformat.size", "Heading"),
            (.bold, "bold", "Bold"),
            (.italic, "italic", "Italic"),
            (.strikethrough, "strikethrough", "Strikethrough"),
            (.code, "chevron.left.forwardslash.chevron.right", "Inline Code")
        ]
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false

        for (flag, symbol, name) in styles {
            let button = makeButton(symbol: symbol, name: name, action: .style(flag))
            styleButtons.append((flag, button))
            stack.addArrangedSubview(button)
        }
        stack.addArrangedSubview(makeButton(symbol: "link", name: "Link", action: .link))
        stack.addArrangedSubview(makeButton(symbol: "keyboard.chevron.compact.down", name: "Hide Keyboard", action: .hideKeyboard))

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

    /// Lights the buttons of the styles the next typed character will take.
    func show(_ styles: TextStyleFlags) {
        for (flag, button) in styleButtons where button.isSelected != styles.contains(flag) {
            button.isSelected = styles.contains(flag)
        }
    }

    private func makeButton(symbol: String, name: String, action: Action) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: symbol)
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        configuration.background.cornerRadius = 9
        configuration.background.backgroundInsets = NSDirectionalEdgeInsets(top: 3, leading: 4, bottom: 3, trailing: 4)

        let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
            self?.onAction?(action)
        })
        button.accessibilityLabel = name
        button.configurationUpdateHandler = { button in
            var configuration = button.configuration
            configuration?.baseForegroundColor = button.isSelected ? button.tintColor : .label
            configuration?.background.backgroundColor = button.isSelected ? button.tintColor.withAlphaComponent(0.18) : .clear
            button.configuration = configuration
        }
        return button
    }
}
