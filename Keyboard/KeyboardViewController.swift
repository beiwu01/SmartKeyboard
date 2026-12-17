import UIKit

/// 按键：记住自己平时的颜色，按下时变色、松开时还原
final class KeyButton: UIButton {
    var normalColor: UIColor = .white {
        didSet { backgroundColor = normalColor }
    }
}

/// 智能键盘
/// 删除键：点一下删一个字，长按连续删除，上滑（键变红）松手全部删除。
final class KeyboardViewController: UIInputViewController {

    private enum Layer { case letters, numbers }

    private var layer: Layer = .letters
    private var shiftOn = false
    private var capsLock = false
    private var lastShiftTap = Date.distantPast

    private let rowsStack = UIStackView()
    private var letterButtons: [UIButton] = []
    private weak var shiftButton: UIButton?
    private weak var deleteButton: KeyButton?
    private var builtWithGlobe: Bool?

    // 删除键状态
    private var repeatTimer: Timer?
    private var touchStartY: CGFloat = 0
    private var didSwipeUp = false
    private let swipeThreshold: CGFloat = 40

    private let letterRows: [[String]] = [
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
        ["z", "x", "c", "v", "b", "n", "m"]
    ]
    private let numberRows: [[String]] = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
        ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""],
        [".", ",", "?", "!", "'"]
    ]

    // MARK: - 颜色

    private let keyColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.42, alpha: 1) : .white }
    private let specialKeyColor = UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(white: 0.27, alpha: 1)
        : UIColor(red: 0.68, green: 0.70, blue: 0.74, alpha: 1) }
    private let pressedColor = UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(white: 0.55, alpha: 1)
        : UIColor(white: 0.82, alpha: 1) }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()

        rowsStack.axis = .vertical
        rowsStack.spacing = 10
        rowsStack.distribution = .fillEqually
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(rowsStack)

        let height = view.heightAnchor.constraint(equalToConstant: 250)
        height.priority = UILayoutPriority(999)

        NSLayoutConstraint.activate([
            rowsStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 3),
            rowsStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -3),
            rowsStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 10),
            rowsStack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6),
            height
        ])

        rebuild()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 是否需要地球键要等键盘出现时才知道准确值
        if builtWithGlobe != needsInputModeSwitchKey { rebuild() }
        autoShift()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        autoShift()
    }

    // MARK: - 建键盘

    private func rebuild() {
        builtWithGlobe = needsInputModeSwitchKey
        rowsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        letterButtons.removeAll()

        let rows = (layer == .letters) ? letterRows : numberRows

        // 第一、二行：普通键
        for i in 0..<2 {
            let row = makeRow()
            for ch in rows[i] {
                let b = makeCharKey(ch)
                row.addArrangedSubview(b)
            }
            equalizeWidths(in: row)
            if layer == .letters && i == 1 {
                // 第二行左右留半个键的空位，看起来像系统键盘
                rowsStack.addArrangedSubview(padded(row, inset: 18))
            } else {
                rowsStack.addArrangedSubview(row)
            }
        }

        // 第三行：shift + 键 + 删除
        let row3 = makeRow()
        let left: KeyButton
        if layer == .letters {
            left = makeSpecialKey(image: "shift", action: #selector(shiftTapped))
            shiftButton = left
        } else {
            let blank = makeSpecialKey(title: "", action: nil)
            blank.normalColor = .clear
            blank.layer.shadowOpacity = 0
            blank.isUserInteractionEnabled = false
            left = blank
            shiftButton = nil
        }
        row3.addArrangedSubview(left)

        var thirdRowKeys: [KeyButton] = []
        for ch in rows[2] {
            let b = makeCharKey(ch)
            thirdRowKeys.append(b)
            row3.addArrangedSubview(b)
        }

        let del = makeDeleteKey()
        row3.addArrangedSubview(del)
        deleteButton = del

        if let first = thirdRowKeys.first {
            for b in thirdRowKeys.dropFirst() {
                b.widthAnchor.constraint(equalTo: first.widthAnchor).isActive = true
            }
            let mult: CGFloat = (layer == .letters) ? 1.35 : 1.0
            left.widthAnchor.constraint(equalTo: first.widthAnchor, multiplier: mult).isActive = true
            del.widthAnchor.constraint(equalTo: first.widthAnchor, multiplier: mult).isActive = true
        }
        rowsStack.addArrangedSubview(row3)

        // 第四行：123/ABC、地球、空格、换行
        let row4 = makeRow()
        let mode = makeSpecialKey(title: layer == .letters ? "123" : "ABC", action: #selector(modeTapped))
        mode.widthAnchor.constraint(equalToConstant: 48).isActive = true
        row4.addArrangedSubview(mode)

        if needsInputModeSwitchKey {
            let globe = makeSpecialKey(image: "globe", action: nil)
            globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
            globe.widthAnchor.constraint(equalToConstant: 44).isActive = true
            row4.addArrangedSubview(globe)
        }

        let space = makeKeyButton(color: keyColor)
        space.setTitle("space", for: .normal)
        space.titleLabel?.font = .systemFont(ofSize: 16)
        space.addTarget(self, action: #selector(spaceTapped), for: .touchUpInside)
        space.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row4.addArrangedSubview(space)

        let ret = makeSpecialKey(title: "return", action: #selector(returnTapped))
        ret.titleLabel?.font = .systemFont(ofSize: 16)
        ret.widthAnchor.constraint(equalToConstant: 88).isActive = true
        row4.addArrangedSubview(ret)

        rowsStack.addArrangedSubview(row4)

        updateLetterCase()
    }

    private func makeRow() -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 6
        row.distribution = .fill
        return row
    }

    private func equalizeWidths(in row: UIStackView) {
        guard let first = row.arrangedSubviews.first else { return }
        for v in row.arrangedSubviews.dropFirst() {
            v.widthAnchor.constraint(equalTo: first.widthAnchor).isActive = true
        }
    }

    private func padded(_ row: UIStackView, inset: CGFloat) -> UIView {
        let container = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: inset),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -inset),
            row.topAnchor.constraint(equalTo: container.topAnchor),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    // MARK: - 按键

    private func makeKeyButton(color: UIColor) -> KeyButton {
        let b = KeyButton(type: .custom)
        b.normalColor = color
        b.layer.cornerRadius = 5
        b.layer.shadowColor = UIColor.black.cgColor
        b.layer.shadowOpacity = 0.3
        b.layer.shadowOffset = CGSize(width: 0, height: 1)
        b.layer.shadowRadius = 0
        b.setTitleColor(.label, for: .normal)
        b.tintColor = .label

        b.addTarget(self, action: #selector(keyDown(_:)), for: .touchDown)
        b.addTarget(self, action: #selector(keyUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        return b
    }

    private func makeCharKey(_ ch: String) -> KeyButton {
        let b = makeKeyButton(color: keyColor)
        b.setTitle(ch, for: .normal)
        b.accessibilityIdentifier = ch
        b.titleLabel?.font = .systemFont(ofSize: 22)
        b.addTarget(self, action: #selector(charTapped(_:)), for: .touchUpInside)
        if layer == .letters { letterButtons.append(b) }
        return b
    }

    private func makeSpecialKey(title: String? = nil, image: String? = nil, action: Selector?) -> KeyButton {
        let b = makeKeyButton(color: specialKeyColor)
        if let title = title {
            b.setTitle(title, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 16)
        }
        if let image = image {
            b.setImage(UIImage(systemName: image), for: .normal)
        }
        if let action = action {
            b.addTarget(self, action: action, for: .touchUpInside)
        }
        return b
    }

    private func makeDeleteKey() -> KeyButton {
        let b = KeyButton(type: .custom)
        b.normalColor = specialKeyColor
        b.layer.cornerRadius = 5
        b.layer.shadowColor = UIColor.black.cgColor
        b.layer.shadowOpacity = 0.3
        b.layer.shadowOffset = CGSize(width: 0, height: 1)
        b.layer.shadowRadius = 0
        b.tintColor = .label
        b.setImage(UIImage(systemName: "delete.left"), for: .normal)

        let g = UILongPressGestureRecognizer(target: self, action: #selector(handleDeleteGesture(_:)))
        g.minimumPressDuration = 0
        b.addGestureRecognizer(g)
        return b
    }

    @objc private func keyDown(_ b: KeyButton) {
        b.backgroundColor = pressedColor
    }

    @objc private func keyUp(_ b: KeyButton) {
        b.backgroundColor = b.normalColor
    }

    // MARK: - 打字

    @objc private func charTapped(_ b: UIButton) {
        guard let ch = b.accessibilityIdentifier else { return }
        let text = (layer == .letters && shiftOn) ? ch.uppercased() : ch
        textDocumentProxy.insertText(text)
        UIDevice.current.playInputClick()

        if layer == .letters && shiftOn && !capsLock {
            shiftOn = false
            updateLetterCase()
        }
    }

    @objc private func spaceTapped() {
        // 连按两下空格 → 句号 + 空格
        if let before = textDocumentProxy.documentContextBeforeInput,
           before.hasSuffix(" "),
           before.count >= 2,
           let prev = before.dropLast().last,
           prev.isLetter || prev.isNumber {
            textDocumentProxy.deleteBackward()
            textDocumentProxy.insertText(". ")
        } else {
            textDocumentProxy.insertText(" ")
        }
    }

    @objc private func returnTapped() {
        textDocumentProxy.insertText("\n")
    }

    @objc private func modeTapped() {
        layer = (layer == .letters) ? .numbers : .letters
        rebuild()
    }

    @objc private func shiftTapped() {
        let now = Date()
        if now.timeIntervalSince(lastShiftTap) < 0.3 {
            // 双击 shift → 大写锁定
            capsLock = true
            shiftOn = true
        } else if capsLock {
            capsLock = false
            shiftOn = false
        } else {
            shiftOn.toggle()
        }
        lastShiftTap = now
        updateLetterCase()
    }

    /// 句子开头自动大写
    private func autoShift() {
        guard layer == .letters, !capsLock else { return }
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let trimmed = before.trimmingCharacters(in: .whitespaces)
        let shouldShift = before.isEmpty
            || before.hasSuffix("\n")
            || (before.hasSuffix(" ") && (trimmed.hasSuffix(".") || trimmed.hasSuffix("?") || trimmed.hasSuffix("!")))
        if shouldShift != shiftOn {
            shiftOn = shouldShift
            updateLetterCase()
        }
    }

    private func updateLetterCase() {
        for b in letterButtons {
            guard let ch = b.accessibilityIdentifier else { continue }
            b.setTitle(shiftOn ? ch.uppercased() : ch, for: .normal)
        }
        let icon = capsLock ? "capslock.fill" : (shiftOn ? "shift.fill" : "shift")
        shiftButton?.setImage(UIImage(systemName: icon), for: .normal)
    }

    // MARK: - 删除键手势

    @objc private func handleDeleteGesture(_ g: UILongPressGestureRecognizer) {
        let y = g.location(in: view).y

        switch g.state {
        case .began:
            touchStartY = y
            didSwipeUp = false
            deleteButton?.backgroundColor = pressedColor
            deleteOne()
            repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
                self?.startRepeating()
            }

        case .changed:
            if !didSwipeUp && touchStartY - y > swipeThreshold {
                didSwipeUp = true
                stopRepeating()
                deleteButton?.backgroundColor = .systemRed
                deleteButton?.setImage(UIImage(systemName: "trash"), for: .normal)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            } else if didSwipeUp && touchStartY - y < swipeThreshold {
                didSwipeUp = false
                deleteButton?.backgroundColor = pressedColor
                deleteButton?.setImage(UIImage(systemName: "delete.left"), for: .normal)
            }

        case .ended:
            stopRepeating()
            resetDeleteKey()
            if didSwipeUp { deleteAll() }

        default:
            stopRepeating()
            resetDeleteKey()
        }
    }

    private func resetDeleteKey() {
        deleteButton?.backgroundColor = specialKeyColor
        deleteButton?.setImage(UIImage(systemName: "delete.left"), for: .normal)
    }

    private func startRepeating() {
        repeatTimer?.invalidate()
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            self?.deleteOne()
        }
    }

    private func stopRepeating() {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    // MARK: - 删除

    private func deleteOne() {
        textDocumentProxy.deleteBackward()
    }

    /// 全部删除：iOS 只让键盘看到光标前后一小段文字，所以先把光标移到最后，再分批往前删。
    private func deleteAll() {
        deleteBatch(remainingRounds: 300)
    }

    private func deleteBatch(remainingRounds: Int) {
        guard remainingRounds > 0 else { return }
        let proxy = textDocumentProxy

        if let after = proxy.documentContextAfterInput, !after.isEmpty {
            proxy.adjustTextPosition(byCharacterOffset: after.utf16.count)
        }

        let before = proxy.documentContextBeforeInput ?? ""
        let after = proxy.documentContextAfterInput ?? ""
        if before.isEmpty && after.isEmpty { return }

        for _ in 0..<before.count {
            proxy.deleteBackward()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            self?.deleteBatch(remainingRounds: remainingRounds - 1)
        }
    }
}
