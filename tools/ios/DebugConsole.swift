import UIKit

final class DebugConsole: UIStackView {
    private let log = UITextView()
    private let controls = UIStackView()
    private let opener = UIButton(type: .system)
    private var buttons: [UIButton] = []
    private var expanded: [NSLayoutConstraint] = []
    private var revision = -1
    private var timer: Timer?

    static func install(on view: UIView) {
        let console = DebugConsole()
        view.addSubview(console)
        console.translatesAutoresizingMaskIntoConstraints = false
        let area = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            console.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -8),
            console.bottomAnchor.constraint(equalTo: area.bottomAnchor, constant: -8)
        ])
        console.expanded = [
            console.widthAnchor.constraint(equalTo: area.widthAnchor, multiplier: 0.94),
            console.heightAnchor.constraint(equalTo: area.heightAnchor, multiplier: 0.68)
        ]
        console.configure()
    }

    private func configure() {
        let locale = Locale.preferredLanguages.first?.lowercased() ?? "en"
        let zh = locale.hasPrefix("zh")
        let trad = ["hant","-tw","-hk","-mo"].contains { locale.contains($0) }
        let title = zh ? (trad ? "偵錯主控台" : "调试控制台") : "Debug console"
        let clear = zh ? (trad ? "清除" : "清空") : "Clear"
        axis = .vertical
        backgroundColor = UIColor(red: 0.06, green: 0.10, blue: 0.16, alpha: 0.96)
        layer.cornerRadius = 12
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = .init(top: 4, leading: 8, bottom: 4, trailing: 8)
        opener.setTitle(title, for: .normal)
        opener.tintColor = .white
        opener.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            let opening = self.log.isHidden
            self.timer?.invalidate()
            self.expanded.forEach { $0.isActive = opening }
            self.controls.isHidden = !opening
            self.log.isHidden = !opening
            self.opener.setTitle(opening ? "×  "+title : title, for: .normal)
            if opening {
                self.refresh()
                self.timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                    self?.refresh()
                }
            }
        }, for: .touchUpInside)
        addArrangedSubview(opener)
        controls.distribution = .fillEqually
        for level in GameLogger.Level.allCases {
            let button = UIButton(type: .system)
            button.setTitle(String(describing: level), for: .normal)
            button.tintColor = [.systemPurple, .systemTeal, .systemOrange, .systemRed][level.rawValue]
            button.addAction(UIAction { [weak self] _ in GameLogger.toggle(level); self?.refresh() }, for: .touchUpInside)
            controls.addArrangedSubview(button)
            buttons.append(button)
        }
        let reset = UIButton(type: .system)
        reset.setTitle(clear, for: .normal)
        reset.tintColor = .white
        reset.addAction(UIAction { [weak self] _ in GameLogger.clear(); self?.refresh() }, for: .touchUpInside)
        controls.addArrangedSubview(reset)
        controls.isHidden = true
        addArrangedSubview(controls)
        log.isEditable = false
        log.backgroundColor = .clear
        log.textColor = .white
        log.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        log.isHidden = true
        addArrangedSubview(log)
        GameLogger.clear()
    }

    private func refresh() {
        guard let (next, text) = GameLogger.snapshot(after: revision) else { return }
        revision = next
        for (i, button) in buttons.enumerated() {
            button.alpha = GameLogger.mask & (1 << i) == 0 ? 0.4 : 1
        }
        let follow = log.contentOffset.y + log.bounds.height >= log.contentSize.height - 12
        log.text = text
        if follow { log.scrollRangeToVisible(NSRange(location: text.utf16.count, length: 0)) }
    }
    deinit { timer?.invalidate() }
}
