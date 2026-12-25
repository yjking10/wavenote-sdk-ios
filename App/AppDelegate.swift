import UIKit
import WaveNoteSDK
import WaveNoteAudioEngine

@main final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let nav = UINavigationController(rootViewController: HomeController())
        nav.view.tintColor = UIColor(red: 0.09, green: 0.42, blue: 0.51, alpha: 1)
        window.rootViewController = nav; window.makeKeyAndVisible(); self.window = window
        return true
    }
    func applicationDidEnterBackground(_ application: UIApplication) {
        ((window?.rootViewController as? UINavigationController)?.viewControllers.first as? HomeController)?.model.player.stop()
    }
}

final class HomeController: UITableViewController {
    let model = DemoController()
    private var exportingDiagnostics = false
    init() { super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "WaveNote"
        navigationItem.backButtonTitle = "返回"
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "导出日志", style: .plain, target: self, action: #selector(exportDiagnostics))
        navigationItem.rightBarButtonItem?.accessibilityIdentifier = "exportDiagnostics"
        model.changed = { [weak self] in self?.update() }
        update()
    }
    @objc private func exportDiagnostics() {
        guard !exportingDiagnostics, presentedViewController == nil else { return }
        exportingDiagnostics = true
        navigationItem.rightBarButtonItem?.isEnabled = false
        navigationItem.rightBarButtonItem?.title = "正在导出…"
        model.sdk.exportDiagnostics { [weak self] url, error in
            guard let self else { return }
            self.exportingDiagnostics = false
            self.navigationItem.rightBarButtonItem?.isEnabled = true
            self.navigationItem.rightBarButtonItem?.title = "导出日志"
            guard self.viewIfLoaded?.window != nil, self.navigationController?.topViewController === self,
                  self.presentedViewController == nil else { return }
            if let url, error == nil {
                let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                share.popoverPresentationController?.barButtonItem = self.navigationItem.rightBarButtonItem
                self.present(share, animated: true)
            } else {
                let alert = UIAlertController(title: "导出日志失败", message: error?.errorCode == .invalidConfiguration ? "请先配置 SDK 并开启生产诊断。" : "暂时无法生成日志文件，请稍后重试。", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "确定", style: .default))
                self.present(alert, animated: true)
            }
        }
    }
    private func update() {
        if model.flow.ready, let sn = model.sdk.connectedDevice?.serialNumber {
            let button = UIButton(type: .system)
            button.setTitle(sn, for: .normal); button.titleLabel?.font = .monospacedSystemFont(ofSize: 14, weight: .semibold)
            button.accessibilityIdentifier = "connectedSN"
            button.addTarget(self, action: #selector(settings), for: .touchUpInside)
            navigationItem.titleView = button
        } else {
            navigationItem.titleView = nil
            if navigationController?.topViewController !== self && !(navigationController?.topViewController is BluetoothFirmwareController)
                && !(navigationController?.topViewController is LocalDownloadsController) {
                navigationController?.dismiss(animated: false)
                navigationController?.popToRootViewController(animated: false)
            }
        }
        tableView.reloadData()
        for page in navigationController?.viewControllers ?? [] {
            (page as? BluetoothFirmwareController)?.updateStatus()
            (page as? SettingsController)?.tableView.reloadData()
            (page as? PowerController)?.tableView.reloadData()
            (page as? GainController)?.updateStatus()
            (page as? RecordingDetailController)?.tableView.reloadData()
        }
    }
    @objc private func settings() {
        guard model.flow.ready else { return }
        navigationController?.pushViewController(SettingsController(model: model), animated: true)
    }
    func showFirmware() {
        if let page = navigationController?.viewControllers.first(where: { $0 is BluetoothFirmwareController }) {
            navigationController?.popToViewController(page, animated: true)
        } else { navigationController?.pushViewController(BluetoothFirmwareController(model: model), animated: true) }
    }
    private var connectionRows: Int { model.flow.ready ? (model.bleInvestigationAvailable ? 7 : 6) : 3 }
    private var localDownloadsRow: Int { connectionRows + (model.firmware.hasSession ? 1 : 0) }
    override func numberOfSections(in tableView: UITableView) -> Int { model.flow.ready || model.flow.showsNearby ? 2 : 1 }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { section == 0 ? "连接设备" : !model.flow.ready ? "附近设备" : model.library.isRecording ? "当前录音" : "录音文件" }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 1 && model.flow.ready { return model.player.message.isEmpty ? "音频仅保存在本机。左滑已完成文件可删除本地音频。" : model.player.message }
        return section == 0 ? "演示身份：本地模拟。绑定记录仅在本机保存，两端不共享。" : "选择设备后绑定并连接；已绑定设备直接连接。"
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? localDownloadsRow + 1 : !model.flow.ready ? max(1, model.devices.count) : model.library.isRecording ? 1 : 1 + model.library.rows.count }
    override func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.numberOfLines = 0; cell.detailTextLabel?.numberOfLines = 0
        cell.textLabel?.font = .preferredFont(forTextStyle: .body); cell.textLabel?.adjustsFontForContentSizeCategory = true
        if path.section == 1 && model.flow.ready {
            if model.library.isRecording {
                cell.textLabel?.text = model.library.recording.state == 3 ? "录音已暂停" : "正在录音"
                cell.textLabel?.textColor = .systemRed; cell.detailTextLabel?.text = "点击查看当前文件名和录音时长 · 文件同步已暂停"
                cell.accessoryType = .disclosureIndicator
            } else if path.row == 0 {
                cell.textLabel?.text = model.library.busy ? "停止同步" : "重新同步文件"
                cell.textLabel?.textColor = view.tintColor
                cell.detailTextLabel?.text = "\(model.library.syncCountText)\n\(model.library.message)"
                cell.accessibilityValue = model.library.syncCountText
            } else {
                let row = model.library.rows[path.row - 1]
                cell.textLabel?.text = row.file.name
                let percent = row.file.size > 0 ? Int(Double(row.received) / Double(row.file.size) * 100) : 0
                cell.detailTextLabel?.text = "\(row.file.mode == 1 ? "Note" : "Call") · \(row.status) · \(percent)%\(row.speedText)\(row.durationText)\n\(ByteCountFormatter.string(fromByteCount: row.received, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: row.file.size, countStyle: .file))"
                if let path = row.localPath {
                    let button = UIButton(type: .system)
                    button.setTitle("播放", for: .normal)
                    button.frame = CGRect(x: 0, y: 0, width: 64, height: 44)
                    button.addAction(UIAction { [weak self] _ in
                        guard let self else { return }
                        self.navigationController?.pushViewController(DemoPlayerController(model: self.model, source: path, fileName: row.file.name), animated: true)
                    }, for: .touchUpInside)
                    cell.accessoryView = button
                } else {
                    let progress = UIProgressView(progressViewStyle: .default); progress.progress = Float(percent) / 100
                    progress.frame = CGRect(x: 0, y: 0, width: 80, height: 4); cell.accessoryView = progress
                }
            }
        } else if path.section == 0 {
            if path.row == localDownloadsRow {
                cell.textLabel?.text = "本地下载"
                cell.accessoryType = .disclosureIndicator
                return cell
            }
            if path.row == connectionRows, model.firmware.hasSession {
                cell.textLabel?.text = "蓝牙固件升级"; cell.detailTextLabel?.text = model.firmware.flow.title
                cell.accessoryType = .disclosureIndicator; cell.accessibilityIdentifier = "otaStatus"
                return cell
            }
            if path.row == 6 {
                cell.textLabel?.text = "排查 BLE 长文件下载"
                cell.detailTextLabel?.text = model.bleInvestigationStatus.isEmpty ? "对设备上的 7 MB 文件重复下载六轮" : model.bleInvestigationStatus
                cell.textLabel?.textColor = view.tintColor
                cell.isUserInteractionEnabled = !model.flow.busy && !model.library.busy && !model.bleInvestigationRunning && model.sdk.recording.snapshot.state == .stopped
                cell.textLabel?.alpha = cell.isUserInteractionEnabled ? 1 : 0.45
                cell.detailTextLabel?.alpha = cell.isUserInteractionEnabled ? 1 : 0.45
                cell.accessibilityIdentifier = "bleGapInvestigation"
                return cell
            }
            if path.row == 3 {
                cell.textLabel?.text = model.wifiButtonTitle
                cell.detailTextLabel?.text = model.wifiButtonDetail
                cell.textLabel?.textColor = model.wifiTransferActive ? .systemRed : view.tintColor
                // A running BLE download may be switched to Wi-Fi: the controller stops it,
                // preserves its resume point, then opens the fast-transfer workflow.
                let canOpen = (!model.flow.busy || model.library.busy) && model.sdk.recording.snapshot.state == .stopped
                cell.isUserInteractionEnabled = model.wifiTransferActive || canOpen
                cell.textLabel?.alpha = cell.isUserInteractionEnabled ? 1 : 0.45
                cell.detailTextLabel?.alpha = cell.isUserInteractionEnabled ? 1 : 0.45
                cell.accessibilityIdentifier = "wifiTransfer"
                return cell
            }
            if path.row == 4 || path.row == 5 {
                let state = model.sdk.recording.snapshot.state
                let starting = path.row == 4
                cell.textLabel?.text = starting ? "开始录音" : "停止录音"
                cell.detailTextLabel?.text = starting ? "设备空闲时开始录音" : "结束正在进行或已暂停的录音"
                cell.textLabel?.textColor = starting ? view.tintColor : .systemRed
                cell.isUserInteractionEnabled = !model.flow.busy && !model.library.busy && (starting ? state == .stopped : state == .recording || state == .paused)
                cell.textLabel?.alpha = cell.isUserInteractionEnabled ? 1 : 0.45
                cell.detailTextLabel?.alpha = cell.isUserInteractionEnabled ? 1 : 0.45
                cell.accessibilityIdentifier = starting ? "startRecording" : "stopRecording"
                return cell
            }
            cell.textLabel?.text = ["开始扫描", model.bluetooth, model.status][path.row]
            if path.row == 0 { cell.textLabel?.textColor = model.flow.busy || model.flow.ready ? .secondaryLabel : view.tintColor; cell.accessibilityIdentifier = "scan" }
            if path.row == 1 && model.sdk.bluetoothState == .unauthorized { cell.accessoryType = .disclosureIndicator }
        } else if model.devices.isEmpty { cell.textLabel?.text = "扫描后，附近的 Note 设备会显示在这里。"; cell.textLabel?.textColor = .secondaryLabel }
        else {
            let d = model.devices[path.row]
            cell.textLabel?.text = d.serialNumber; cell.textLabel?.font = .monospacedSystemFont(ofSize: 15, weight: .medium)
            cell.detailTextLabel?.text = "\(d.name ?? "Note") · \(d.rssi) dBm · \(model.identity.isBound(d.serialNumber) ? "已绑定" : "未绑定")"
            cell.accessoryType = .disclosureIndicator
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        if path.section == 1 && model.flow.ready {
            if model.library.isRecording { navigationController?.pushViewController(RecordingDetailController(model: model), animated: true) }
            else if path.row == 0 { if model.library.busy { model.library.stop() } else { model.syncFiles() } }
        } else if path.section == 0 {
            if path.row == localDownloadsRow {
                navigationController?.pushViewController(LocalDownloadsController(files: model.sdk.files), animated: true)
                return
            }
            if path.row == connectionRows, model.firmware.hasSession { showFirmware(); return }
            if path.row == 0 { model.scan() }
            if path.row == 1 && model.sdk.bluetoothState == .unauthorized, let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            if path.row == 3 { model.toggleWiFiTransfer() }
            if path.row == 4 { model.startRecording() }
            if path.row == 5 { model.stopRecording() }
            if path.row == 6 { model.investigateBLEDownload() }
        } else if !model.devices.isEmpty { model.select(model.devices[path.row]) }
    }
    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard indexPath.section == 1, model.flow.ready, !model.library.isRecording, indexPath.row > 0,
              indexPath.row - 1 < model.library.rows.count else { return nil }
        let row = model.library.rows[indexPath.row - 1]
        guard row.localPath != nil, !model.library.busy else { return nil }
        let action = UIContextualAction(style: .destructive, title: "删除") { [weak self] _, _, completion in
            self?.model.library.deleteLocalAudio(row.file) { error in
                if let error { self?.model.status = error; self?.model.changed?() }
                completion(error == nil)
            }
        }
        return UISwipeActionsConfiguration(actions: [action])
    }
}

private final class LocalDownloadsController: UITableViewController {
    private let files: WaveNoteFiles
    private var items: [WaveNoteLocalAudio] = []
    private var status = "正在读取…"

    init(files: WaveNoteFiles) { self.files = files; super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "本地下载"
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "刷新", style: .plain, target: self, action: #selector(refresh))
        refresh()
    }

    @objc private func refresh() {
        navigationItem.rightBarButtonItem?.isEnabled = false
        items = []; status = "正在读取…"; tableView.reloadData()
        files.listLocalAudio { [weak self] items, error in
            guard let self else { return }
            self.items = items ?? []
            self.status = error.map { "读取失败 · \($0.code) · \($0.operation)" } ?? "暂无已下载录音"
            self.navigationItem.rightBarButtonItem?.isEnabled = true
            self.tableView.reloadData()
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { max(1, items.count) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.selectionStyle = .none
        guard !items.isEmpty else { cell.textLabel?.text = status; return cell }
        let audio = items[indexPath.row]
        let mode = audio.mode == .note ? "Note" : "Call"
        let size = ByteCountFormatter.string(fromByteCount: audio.oggBytes, countStyle: .file)
        let duration = DemoNativePlayer.timeText(milliseconds: Int64(audio.duration * 1_000))
        cell.textLabel?.text = audio.fileName
        cell.detailTextLabel?.numberOfLines = 0
        cell.detailTextLabel?.text = "\(audio.serialNumber) · \(mode) · \(size) · \(duration)\n\(audio.completedAt.formatted())"
        return cell
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard indexPath.row < items.count else { return nil }
        let audio = items[indexPath.row]
        let action = UIContextualAction(style: .destructive, title: "删除本地音频") { [weak self] _, _, complete in
            guard let self else { complete(false); return }
            self.files.deleteLocalAudio(serialNumber: audio.serialNumber, mode: audio.mode, fileName: audio.fileName) { error in
                complete(error == nil)
                if let error {
                    let alert = UIAlertController(title: "删除失败", message: "\(error.code) · \(error.operation)", preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "确定", style: .default))
                    self.present(alert, animated: true)
                } else { self.refresh() }
            }
        }
        let config = UISwipeActionsConfiguration(actions: [action])
        config.performsFirstActionWithFullSwipe = false
        return config
    }
}

/// 已同步音频的独立播放器页面。界面以波形、时间轴和少量直接控制为主，避免在文件列表中塞入播放状态。
final class DemoPlayerController: UIViewController {
    private let model: DemoController
    private let source: String
    private let fileName: String
    private let waveform = DemoWaveformView()
    private let slider = UISlider()
    private let elapsed = UILabel()
    private let duration = UILabel()
    private let playButton = UIButton(type: .system)
    private let backButton = UIButton(type: .system)
    private let forwardButton = UIButton(type: .system)
    private let noiseButton = UIButton(type: .system)
    private let status = UILabel()
    private var observation: UUID?
    private var waveformSampleCount = 0
    private var hasLoaded = false
    private let noiseLevels: [(String, NoiseSuppressionLevel)] = [
        ("关闭", .off), ("轻度", .light), ("均衡", .balanced), ("强力", .strong)
    ]

    init(model: DemoController, source: String, fileName: String) {
        self.model = model
        self.source = source
        self.fileName = fileName
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "播放器"
        view.backgroundColor = .systemGroupedBackground

        let name = UILabel()
        name.text = fileName
        name.font = .preferredFont(forTextStyle: .headline)
        name.textAlignment = .center
        name.numberOfLines = 2
        name.adjustsFontForContentSizeCategory = true

        let card = UIView()
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 28
        card.translatesAutoresizingMaskIntoConstraints = false

        waveform.translatesAutoresizingMaskIntoConstraints = false
        waveform.accessibilityLabel = "音频波形"
        waveform.progress = 0

        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.minimumTrackTintColor = UIColor(red: 0.11, green: 0.10, blue: 0.18, alpha: 1)
        slider.maximumTrackTintColor = .tertiarySystemFill
        slider.accessibilityLabel = "播放进度"
        slider.addTarget(self, action: #selector(seek), for: .valueChanged)

        [elapsed, duration].forEach {
            $0.font = .monospacedDigitSystemFont(ofSize: 16, weight: .medium)
            $0.textColor = .secondaryLabel
            $0.adjustsFontForContentSizeCategory = true
        }
        duration.textAlignment = .right
        let times = UIStackView(arrangedSubviews: [elapsed, duration])
        times.distribution = .fillEqually

        configureControl(playButton, title: "播放", prominent: true, action: #selector(togglePlayback))
        configureControl(backButton, title: "后退 15 秒", action: #selector(skipBack))
        configureControl(forwardButton, title: "前进 15 秒", action: #selector(skipForward))
        let controls = UIStackView(arrangedSubviews: [backButton, playButton, forwardButton])
        controls.axis = .horizontal
        controls.alignment = .center
        controls.distribution = .fillEqually
        controls.spacing = 8

        configureControl(noiseButton, title: "降噪：均衡")
        noiseButton.showsMenuAsPrimaryAction = true
        noiseButton.accessibilityHint = "选择降噪程度"

        status.font = .preferredFont(forTextStyle: .footnote)
        status.textAlignment = .center
        status.textColor = .secondaryLabel
        status.numberOfLines = 0
        status.adjustsFontForContentSizeCategory = true

        let content = UIStackView(arrangedSubviews: [name, waveform, slider, times, controls, noiseButton, status])
        content.axis = .vertical
        content.spacing = 18
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        view.addSubview(card)

        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            card.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            card.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 28),
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 24),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -24),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 28),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28),
            waveform.heightAnchor.constraint(equalToConstant: 132),
            playButton.heightAnchor.constraint(equalToConstant: 56),
            noiseButton.heightAnchor.constraint(equalToConstant: 48)
        ])
        render()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if observation == nil { observation = model.player.observe { [weak self] in self?.render() } }
        if hasLoaded, waveformSampleCount > 0, model.player.path != source {
            model.player.load(source, waveformSampleCount: waveformSampleCount)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let count = DemoWaveformView.sampleCount(for: waveform.bounds.width, displayScale: traitCollection.displayScale)
        guard count > 0, count != waveformSampleCount else { return }
        waveformSampleCount = count
        if hasLoaded { model.player.reloadWaveform(sampleCount: count) }
        else { loadIfPossible() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 首次布局可能发生在视图加入 window 之前，且后续不会再触发布局。
        // 页面可见时再次确认，确保首次进入也会准备音频和生成波形。
        loadIfPossible()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let observation { model.player.removeObserver(observation); self.observation = nil }
        if isMovingFromParent { model.player.stop() }
    }

    @objc private func togglePlayback() { model.player.toggle() }
    @objc private func skipBack() { model.player.skip(seconds: -15) }
    @objc private func skipForward() { model.player.skip(seconds: 15) }
    @objc private func seek() {
        let total = max(model.player.durationMilliseconds, 1)
        model.player.seek(to: Int64((Double(slider.value) * Double(total)).rounded()))
    }

    private func loadIfPossible() {
        guard !hasLoaded, view.window != nil else { return }
        let count = DemoWaveformView.sampleCount(for: waveform.bounds.width, displayScale: traitCollection.displayScale)
        guard count > 0 else {
            view.setNeedsLayout()
            return
        }
        waveformSampleCount = count
        hasLoaded = true
        model.player.load(source, waveformSampleCount: count)
    }

    private func configureControl(_ button: UIButton, title: String, prominent: Bool = false, action: Selector? = nil) {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        configuration.cornerStyle = .capsule
        configuration.baseForegroundColor = prominent ? .white : view.tintColor
        configuration.baseBackgroundColor = prominent ? UIColor(red: 0.11, green: 0.10, blue: 0.18, alpha: 1) : .tertiarySystemFill
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .preferredFont(forTextStyle: .subheadline)
            return attributes
        }
        button.configuration = configuration
        if let action { button.addTarget(self, action: action, for: .touchUpInside) }
    }

    private func updateNoiseMenu(selected: NoiseSuppressionLevel) {
        noiseButton.menu = UIMenu(options: .singleSelection, children: noiseLevels.map { title, level in
            UIAction(title: title, state: level == selected ? .on : .off) { [weak self] _ in
                self?.model.player.setNoiseSuppressionLevel(level)
            }
        })
    }

    private func render() {
        guard isViewLoaded else { return }
        let player = model.player
        waveform.samples = player.waveformSamples
        waveform.progress = player.fraction
        if !slider.isTracking { slider.value = player.fraction }
        elapsed.text = DemoNativePlayer.timeText(milliseconds: player.positionMilliseconds)
        duration.text = DemoNativePlayer.timeText(milliseconds: player.durationMilliseconds)
        playButton.configuration?.title = player.playing ? "暂停" : "播放"
        playButton.isEnabled = !player.preparing && player.path != nil
        backButton.isEnabled = !player.preparing && player.durationMilliseconds > 0
        forwardButton.isEnabled = backButton.isEnabled
        noiseButton.configuration?.title = "降噪：\(player.noiseTitle)"
        updateNoiseMenu(selected: player.noiseLevel)
        status.text = player.waveformLoading ? "正在生成波形…" : (player.message.isEmpty ? "准备音频后可播放" : player.message)
        slider.accessibilityValue = player.timeText
    }
}

private final class DemoWaveformView: UIView {
    private static let physicalBarWidth: CGFloat = 2
    private static let physicalSpacing: CGFloat = 2
    private let remainingLayer = CAShapeLayer()
    private let playedLayer = CAShapeLayer()
    private let playedMaskLayer = CALayer()
    private var waveformSize = CGSize.zero
    private var needsWaveformPathUpdate = true

    var samples: [Float] = [] {
        didSet {
            guard samples != oldValue else { return }
            needsWaveformPathUpdate = true
            setNeedsLayout()
        }
    }
    var progress: Float = 0 {
        didSet {
            guard progress != oldValue else { return }
            updateProgressMask()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureLayers()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureLayers()
    }

    /// 每条波形与相邻波形均保留 2 个物理像素；提取数随实际可用宽度变化。
    static func sampleCount(for width: CGFloat, displayScale: CGFloat) -> Int {
        guard width > 0, displayScale > 0 else { return 0 }
        let barWidth = physicalBarWidth / displayScale
        let spacing = physicalSpacing / displayScale
        return max(1, Int(((width + spacing) / (barWidth + spacing)).rounded(.down)))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if needsWaveformPathUpdate || waveformSize != bounds.size {
            updateWaveformPath()
            waveformSize = bounds.size
            needsWaveformPathUpdate = false
        }
        updateProgressMask()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateColors()
    }

    private func configureLayers() {
        clipsToBounds = true
        [remainingLayer, playedLayer].forEach {
            $0.fillColor = nil
            $0.lineCap = .round
            layer.addSublayer($0)
        }
        playedMaskLayer.backgroundColor = UIColor.black.cgColor
        playedLayer.mask = playedMaskLayer
        updateColors()
    }

    private func updateWaveformPath() {
        let displayScale = max(traitCollection.displayScale, 1)
        let values = samples.isEmpty ? Array(repeating: Float(0.12), count: Self.sampleCount(for: bounds.width, displayScale: displayScale)) : samples
        guard !values.isEmpty else { return }
        let count = max(values.count, 1)
        let spacing = Self.physicalSpacing / displayScale
        let barWidth = max(1 / displayScale, (bounds.width - CGFloat(count - 1) * spacing) / CGFloat(count))
        let center = bounds.midY
        let maxHeight = bounds.height * 0.82
        let path = CGMutablePath()

        for index in 0..<count {
            let value = min(max(CGFloat(abs(values[index])), 0.08), 1)
            let height = max(7, value * maxHeight)
            let x = CGFloat(index) * (barWidth + spacing) + barWidth / 2
            path.move(to: CGPoint(x: x, y: center - height / 2))
            path.addLine(to: CGPoint(x: x, y: center + height / 2))
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        remainingLayer.contentsScale = displayScale
        playedLayer.contentsScale = displayScale
        playedMaskLayer.contentsScale = displayScale
        remainingLayer.frame = bounds
        playedLayer.frame = bounds
        remainingLayer.lineWidth = barWidth
        playedLayer.lineWidth = barWidth
        remainingLayer.path = path
        playedLayer.path = path
        CATransaction.commit()
    }

    private func updateProgressMask() {
        let fraction = min(max(CGFloat(progress), 0), 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playedMaskLayer.frame = CGRect(x: 0, y: 0, width: bounds.width * fraction, height: bounds.height)
        CATransaction.commit()
    }

    private func updateColors() {
        remainingLayer.strokeColor = UIColor.secondaryLabel.withAlphaComponent(0.40).cgColor
        playedLayer.strokeColor = UIColor(red: 0.11, green: 0.10, blue: 0.18, alpha: 1).cgColor
    }
}

final class SettingsController: UITableViewController {
    struct Row {
        let title: String
        let value: String
        var action: (() -> Void)? = nil
        var showsBatteryActions = false
    }
    let model: DemoController
    init(model: DemoController) { self.model = model; super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "设备设置"
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "刷新", style: .plain, target: self, action: #selector(refresh))
        model.refresh(includePower: false)
    }
    @objc private func refresh() { model.refresh() }
    private func value(_ number: NSNumber?) -> String { number?.stringValue ?? "未知" }
    private func info(_ title: String, _ text: String) { navigationController?.pushViewController(TextPage(title: title, text: text), animated: true) }
    private var groups: [(String, [Row])] {
        let s = model.snapshot
        let mode = model.mode == 1 ? "Note 模式" : model.mode == 2 ? "Call 模式" : "未知"
        let battery = s?.batteryLevel.map { "\($0)%" } ?? "未知"
        let charging = s?.charging == 1 ? "充电中" : s?.charging == 0 ? "未充电" : "未知"
        let disk: String
        if let used = s?.storageUsed?.doubleValue, let total = s?.storageTotal?.doubleValue, total > 0 {
            disk = "\(value(s?.storageUsed)) / \(value(s?.storageTotal))（\(Int(used / total * 100))%）"
        } else { disk = "未知" }
        return [
            ("通用", [Row(title: "设备名称", value: s?.deviceName ?? model.sdk.connectedDevice?.name ?? "未知"),
                      Row(title: "SN", value: model.sdk.connectedDevice?.serialNumber ?? "未知"),
                      Row(title: "模式", value: mode, action: { self.info("录音模式", "当前：\(mode)\n\nNote 模式用于现场录音；Call 模式用于通话录音。请使用设备物理开关切换，页面随设备状态更新。") }),
                      Row(title: "电量", value: "\(battery) · \(charging)", action: { self.info("电量", "电量：\(battery)\n充电状态：\(charging)\n\n电量较低时请及时充电。") }),
                      Row(title: "", value: "", showsBatteryActions: true),
                      Row(title: "存储", value: disk, action: { self.info("设备存储", "已用 / 总量：\(disk)\n\n容量保留设备原始单位。此页面仅查看使用情况，不清空设备内容。") }),
                      Row(title: "固件版本", value: s?.firmwareVersion ?? "未知"),
                      Row(title: "蓝牙固件升级", value: "本地固件", action: { (self.navigationController?.viewControllers.first as? HomeController)?.showFirmware() }),
                      Row(title: "自动关机", value: DemoFlow.minutes(s?.autoPowerOffMinutes?.intValue), action: { self.autoPower() })]),
            ("隐私与安全", [Row(title: "USB 访问", value: DemoValues.usb(s?.usbEnabled?.intValue), action: { self.usb() }),
                       Row(title: "设备文件 Log", value: s?.deviceLog == 1 ? "打开" : s?.deviceLog == 0 ? "关闭" : "未知")]),
            ("高级录音设置", [Row(title: "麦克风增益", value: value(s?.microphoneGain), action: { self.gain(microphone: true) }),
                           Row(title: "振动传感器增益", value: value(s?.vibrationGain), action: { self.gain(microphone: false) }),
                           Row(title: "录音文件时长", value: "1–5 小时", action: { self.chooseRecordingDuration() })]),
            ("连接管理", [Row(title: "断开连接", value: "", action: { self.model.disconnect() }),
                        Row(title: "解绑设备", value: "", action: { self.confirm("解绑设备", "仅解除本机演示账户归属，不清空设备内容。") { self.model.unbind() } }),
                        Row(title: "解绑设备并清空内容", value: "", action: { self.confirm("解绑设备并清空内容", "R202 将解除本机演示账户归属并永久清空设备内容，此操作不可恢复；其他设备仅解绑。") { self.model.unbind(eraseDeviceFiles: true) } })])
        ]
    }
    override func numberOfSections(in tableView: UITableView) -> Int { groups.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { groups[section].0 }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 { return model.status }
        if section == 1 { return "USB 访问允许通过线缆访问设备内容，不表示线缆已连接。文件 Log 查询 110；开关发送 222 并回读确认，与 SDK 控制台日志独立。" }
        if section == 2 { return "原始整数 0–255，数值不代表分贝或百分比。" }
        return "演示身份：本地模拟"
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { groups[section].1.count }
    override func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let row = groups[path.section].1[path.row]
        if row.showsBatteryActions { return batteryActionsCell() }
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.text = row.title; cell.detailTextLabel?.text = row.value; cell.detailTextLabel?.numberOfLines = 0
        cell.textLabel?.font = .preferredFont(forTextStyle: .body); cell.detailTextLabel?.font = .preferredFont(forTextStyle: .subheadline)
        cell.textLabel?.adjustsFontForContentSizeCategory = true; cell.detailTextLabel?.adjustsFontForContentSizeCategory = true
        cell.accessoryType = row.action == nil ? .none : .disclosureIndicator
        cell.textLabel?.textColor = path.section == 3 ? .systemRed : .label
        if path.section == 1 {
            let toggle = UISwitch()
            if path.row == 0 {
                toggle.isOn = model.snapshot?.usbEnabled == 1
                toggle.isEnabled = DemoValues.canSetUSB(model.snapshot?.usbEnabled?.intValue) && !model.flow.busy
                toggle.addTarget(self, action: #selector(toggleUSB(_:)), for: .valueChanged)
            } else {
                toggle.isOn = model.snapshot?.deviceLog == 1
                toggle.isEnabled = model.snapshot?.deviceLog != nil && !model.flow.busy
                toggle.addTarget(self, action: #selector(toggleDeviceLog(_:)), for: .valueChanged)
            }
            cell.accessoryView = toggle
        }
        return cell
    }
    private func batteryActionsCell() -> UITableViewCell {
        let cell = UITableViewCell()
        cell.selectionStyle = .none
        let buttons = UIStackView()
        buttons.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
        buttons.distribution = .fillEqually
        buttons.spacing = 8
        let actions: [(String, WaveNoteSetting)] = [("获取充电状态", .charging), ("获取电量", .battery)]
        for (title, setting) in actions {
            var configuration = UIButton.Configuration.tinted()
            configuration.title = title
            let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
                self?.model.readSettings([setting])
            })
            button.isEnabled = model.flow.ready && !model.flow.busy
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            buttons.addArrangedSubview(button)
        }
        buttons.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(buttons)
        let margins = cell.contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            buttons.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            buttons.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            buttons.topAnchor.constraint(equalTo: margins.topAnchor),
            buttons.bottomAnchor.constraint(equalTo: margins.bottomAnchor)
        ])
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        guard model.flow.ready else { return }
        if model.flow.busy { return }
        groups[path.section].1[path.row].action?()
    }
    @objc private func toggleUSB(_ sender: UISwitch) {
        let enabled = sender.isOn; sender.isOn = model.snapshot?.usbEnabled == 1
        model.control { self.model.sdk.deviceSettings.setUSBEnabled(enabled, completion: $0) }
    }
    @objc private func toggleDeviceLog(_ sender: UISwitch) {
        let enabled = sender.isOn; sender.isOn = model.snapshot?.deviceLog == 1
        model.control { self.model.sdk.maintenance.setDeviceLogEnabled(enabled, completion: $0) }
    }
    private func usb() { info("USB 访问", "开启后允许通过 USB 访问设备内容。请使用右侧开关设置；未知状态请先刷新。") }
    private func gain(microphone: Bool) {
        navigationController?.pushViewController(GainController(model: model, microphone: microphone), animated: true)
    }
    private func autoPower() {
        let page = PowerController(model: model); navigationController?.pushViewController(page, animated: true)
    }
    private func chooseRecordingDuration() {
        let alert = UIAlertController(title: "录音文件时长", message: "达到所选时长后，设备创建新文件并继续录音。", preferredStyle: .alert)
        for hours in 1...5 {
            let title = hours == 5 ? "5 小时（设备默认）" : "\(hours) 小时"
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self, self.model.flow.ready else { return }
                self.model.control(confirmation: "录音文件时长已设为 \(hours) 小时") {
                    self.model.sdk.deviceSettings.setMaximumRecordingDuration(hours: hours, completion: $0)
                }
            })
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }
    private func confirm(_ title: String, _ message: String, action: @escaping () -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确认", style: .destructive) { _ in action() }); present(alert, animated: true)
    }
}

final class TextPage: UIViewController {
    let text: String
    init(title: String, text: String) { self.text = text; super.init(nibName: nil, bundle: nil); self.title = title }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .systemGroupedBackground
        let label = UITextView(); label.text = text; label.isEditable = false; label.backgroundColor = .clear
        label.font = .preferredFont(forTextStyle: .body); label.adjustsFontForContentSizeCategory = true
        label.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(label)
        NSLayoutConstraint.activate([label.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20), label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20), label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20), label.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)])
    }
}

final class GainController: UIViewController {
    let model: DemoController; let microphone: Bool
    let input = UITextField(); let stepper = UIStepper(); let message = UILabel()
    private let saveButton = UIButton(type: .system)
    init(model: DemoController, microphone: Bool) { self.model = model; self.microphone = microphone; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad(); title = microphone ? "麦克风增益" : "振动传感器增益"; view.backgroundColor = .systemGroupedBackground
        let current = microphone ? model.snapshot?.microphoneGain : model.snapshot?.vibrationGain
        input.text = current?.stringValue; input.placeholder = "请输入 0–255"; input.keyboardType = .numberPad; input.borderStyle = .roundedRect
        input.font = .monospacedDigitSystemFont(ofSize: 28, weight: .medium); input.accessibilityIdentifier = "gainInput"
        stepper.minimumValue = 0; stepper.maximumValue = 255; stepper.stepValue = 1; stepper.value = current?.doubleValue ?? 0
        stepper.addTarget(self, action: #selector(step), for: .valueChanged)
        input.addTarget(self, action: #selector(edited), for: .editingChanged)
        message.text = "原始整数 0–255。点击保存后等待设备回读确认。"; message.numberOfLines = 0
        saveButton.setTitle("保存", for: .normal); saveButton.addTarget(self, action: #selector(self.save), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [message, input, stepper, saveButton]); stack.axis = .vertical; stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24), stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24), stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24)])
    }
    func updateStatus() {
        guard isViewLoaded else { return }
        message.text = model.status
        input.isEnabled = model.flow.ready && !model.flow.busy
        stepper.isEnabled = input.isEnabled; saveButton.isEnabled = input.isEnabled
    }
    @objc private func step() { input.text = String(Int(stepper.value)) }
    @objc private func edited() { if let value = DemoFlow.gain(input.text ?? "") { stepper.value = Double(value) } }
    @objc private func save() {
        guard let value = DemoFlow.gain(input.text ?? "") else { message.text = "请输入 0–255 范围内的整数。"; return }
        guard model.flow.ready, !model.flow.busy else { message.text = "设备忙碌，请稍后重试。"; return }
        view.endEditing(true)
        model.control { completion in
            let callback: (WaveNoteError?) -> Void = { [weak self] error in completion(error); self?.message.text = self?.model.status }
            if microphone { model.sdk.deviceSettings.setMicrophoneGain(value, completion: callback) }
            else { model.sdk.deviceSettings.setVibrationGain(value, completion: callback) }
        }
        message.text = model.status
    }
}

final class PowerController: UITableViewController {
    let model: DemoController; let values = [1, 15, 30, 60, 300, 0]
    init(model: DemoController) { self.model = model; super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() { super.viewDidLoad(); title = "自动关机" }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 7 }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? { "当前：\(DemoFlow.minutes(model.snapshot?.autoPowerOffMinutes?.intValue))\n\(model.status)" }
    override func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.text = path.row == 6 ? "立即关机" : DemoFlow.minutes(values[path.row])
        if path.row == 6 { cell.textLabel?.textColor = .systemRed }
        else { cell.accessoryType = model.snapshot?.autoPowerOffMinutes?.intValue == values[path.row] ? .checkmark : .none }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true); guard model.flow.ready, !model.flow.busy else { return }
        if path.row == 6 {
            let alert = UIAlertController(title: "立即关机？", message: "将中断设备连接。若只有断连通知，结果仍可能未确认。", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "关机", style: .destructive) { _ in self.model.control(shutdown: true) { self.model.sdk.maintenance.shutdown(completion: $0) } }); present(alert, animated: true)
        } else {
            model.control { done in self.model.sdk.deviceSettings.setAutoPowerOff(minutes: self.values[path.row]) { error in done(error); self.tableView.reloadData() } }
            tableView.reloadData()
        }
    }
}

final class RecordingDetailController: UITableViewController {
    let model: DemoController
    private var timer: Timer?
    init(model: DemoController) { self.model = model; super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() { super.viewDidLoad(); title = "当前录音" }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tableView.reloadData() }
    }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); timer?.invalidate(); timer = nil }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
    override func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.text = ["状态", "文件名称", model.recordingClock.estimated ? "录音时长（估算）" : "本次连接已观察时长"][path.row]
        let value = model.library.recording
        cell.detailTextLabel?.text = [value.state == 2 ? "正在录音" : value.state == 3 ? "录音已暂停" : value.state == 1 ? "录音已停止" : "未知", value.name ?? "未知", model.library.isRecording ? DemoRecordingClock.text(model.recordingClock.seconds()) : "—"][path.row]
        cell.detailTextLabel?.numberOfLines = 0
        return cell
    }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "设备没有提供总时长字段。文件名含有效 Unix 秒时间戳时据此估算，并扣除本次连接观察到的暂停；连接前的暂停无法还原。无法解析时仅累计本次观察时长。停止录音后自动同步文件。"
    }
}
