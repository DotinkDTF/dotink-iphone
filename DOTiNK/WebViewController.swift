import UIKit
import WebKit
import Network
import PhotosUI
import UniformTypeIdentifiers

/// La schermata principale dell'app: il sito DOTiNK aperto dentro una cornice nativa.
///
/// Si occupa di ciò che un browser non farebbe: schermata di assenza di connessione,
/// trascinamento per aggiornare, condivisione nativa, apertura dei link esterni in
/// Safari e allegati da fotocamera, galleria o File.
final class WebViewController: UIViewController, WKScriptMessageHandler {

  static weak var shared: WebViewController?

  private let startURLString = "https://ordina.dotink.it/dashboard"
  private let allowedSuffixes = ["dotink.it", "lovable.app"]

  private var webView: WKWebView!
  private let progressView = UIProgressView(progressViewStyle: .bar)
  private let refreshControl = UIRefreshControl()
  private let offlineCard = UIView()
  private let offlineTitle = UILabel()
  private let offlineText = UILabel()
  private let offlineButton = UIButton(type: .system)

  private let pathMonitor = NWPathMonitor()
  private let monitorQueue = DispatchQueue(label: "it.dotink.app.network")
  private var progressObservation: NSKeyValueObservation?
  private var deviceTokenHex: String?
  private var pageIsReady = false
  private var openPanelCompletion: (([URL]?) -> Void)?
  private var pendingDownloadName: String?
  private var downloadDestinations: [ObjectIdentifier: URL] = [:]

  // MARK: - Avvio

  override func viewDidLoad() {
    super.viewDidLoad()
    WebViewController.shared = self
    view.backgroundColor = Self.background

    configureWebView()
    configureProgress()
    configureOfflineCard()
    startNetworkMonitor()

    if let url = URL(string: startURLString) {
      webView.load(URLRequest(url: url))
    }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    if isMovingFromParent {
      WebViewController.shared = nil
    }
  }

  private static let background = UIColor(red: 0xF3 / 255, green: 0xF8 / 255, blue: 0xFA / 255, alpha: 1)
  private static let petrol = UIColor(red: 0x30 / 255, green: 0xA0 / 255, blue: 0xA2 / 255, alpha: 1)

  private func configureWebView() {
    let configuration = WKWebViewConfiguration()
    configuration.allowsInlineMediaPlayback = true
    configuration.mediaTypesRequiringUserActionForPlayback = []

    let content = WKUserContentController()
    content.add(self, name: "dotink")
    content.addUserScript(WKUserScript(
      source: Self.bridgeScript,
      injectionTime: .atDocumentStart,
      forMainFrameOnly: true
    ))
    configuration.userContentController = content

    webView = WKWebView(frame: view.bounds, configuration: configuration)
    webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    webView.navigationDelegate = self
    webView.uiDelegate = self
    webView.allowsBackForwardNavigationGestures = true
    webView.backgroundColor = Self.background
    webView.isOpaque = true
    webView.scrollView.backgroundColor = Self.background
    webView.scrollView.contentInsetAdjustmentBehavior = .automatic
    if #available(iOS 16.4, *) {
      webView.isInspectable = true
    }

    refreshControl.tintColor = Self.petrol
    refreshControl.addTarget(self, action: #selector(reloadFromPull), for: .valueChanged)
    webView.scrollView.addSubview(refreshControl)

    view.addSubview(webView)
  }

  private func configureProgress() {
    progressView.tintColor = Self.petrol
    progressView.trackTintColor = .clear
    progressView.translatesAutoresizingMaskIntoConstraints = false
    progressView.isHidden = true
    view.addSubview(progressView)
    NSLayoutConstraint.activate([
      progressView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      progressView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      progressView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor)
    ])
    progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
      guard let self else { return }
      let value = Float(webView.estimatedProgress)
      self.progressView.setProgress(value, animated: value > self.progressView.progress)
      self.progressView.isHidden = value >= 1.0
    }
  }

  private func configureOfflineCard() {
    offlineCard.backgroundColor = .white
    offlineCard.layer.cornerRadius = 18
    offlineCard.layer.shadowColor = UIColor.black.cgColor
    offlineCard.layer.shadowOpacity = 0.12
    offlineCard.layer.shadowRadius = 18
    offlineCard.layer.shadowOffset = CGSize(width: 0, height: 6)
    offlineCard.isHidden = true
    offlineCard.translatesAutoresizingMaskIntoConstraints = false
    offlineCard.addSubview(offlineTitle)
    offlineCard.addSubview(offlineText)
    offlineCard.addSubview(offlineButton)
    view.addSubview(offlineCard)

    offlineTitle.text = "Connessione mancante"
    offlineTitle.font = .systemFont(ofSize: 19, weight: .semibold)
    offlineTitle.textColor = UIColor(red: 0x14 / 255, green: 0x2B / 255, blue: 0x33 / 255, alpha: 1)
    offlineTitle.textAlignment = .center
    offlineTitle.translatesAutoresizingMaskIntoConstraints = false

    offlineText.text = "Il telefono non prende internet.\nRiprova quando sei di nuovo collegato."
    offlineText.font = .systemFont(ofSize: 15)
    offlineText.textColor = UIColor(red: 0x5A / 255, green: 0x6B / 255, blue: 0x72 / 255, alpha: 1)
    offlineText.textAlignment = .center
    offlineText.numberOfLines = 0
    offlineText.translatesAutoresizingMaskIntoConstraints = false

    offlineButton.setTitle("Riprova", for: .normal)
    offlineButton.setTitleColor(.white, for: .normal)
    offlineButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
    offlineButton.backgroundColor = Self.petrol
    offlineButton.layer.cornerRadius = 12
    offlineButton.contentEdgeInsets = UIEdgeInsets(top: 12, left: 28, bottom: 12, right: 28)
    offlineButton.translatesAutoresizingMaskIntoConstraints = false
    offlineButton.addTarget(self, action: #selector(reloadFromOffline), for: .touchUpInside)

    NSLayoutConstraint.activate([
      offlineCard.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      offlineCard.centerYAnchor.constraint(equalTo: view.centerYAnchor),
      offlineCard.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.82),
      offlineCard.topAnchor.constraint(equalTo: offlineTitle.topAnchor, constant: -24),
      offlineCard.leadingAnchor.constraint(equalTo: offlineTitle.leadingAnchor, constant: -22),
      offlineTitle.trailingAnchor.constraint(equalTo: offlineCard.trailingAnchor, constant: -22),
      offlineText.topAnchor.constraint(equalTo: offlineTitle.bottomAnchor, constant: 10),
      offlineText.leadingAnchor.constraint(equalTo: offlineCard.leadingAnchor, constant: 22),
      offlineText.trailingAnchor.constraint(equalTo: offlineCard.trailingAnchor, constant: -22),
      offlineButton.topAnchor.constraint(equalTo: offlineText.bottomAnchor, constant: 20),
      offlineButton.centerXAnchor.constraint(equalTo: offlineCard.centerXAnchor),
      offlineButton.bottomAnchor.constraint(equalTo: offlineCard.bottomAnchor, constant: -22)
    ])
  }

  private func startNetworkMonitor() {
    pathMonitor.pathUpdateHandler = { [weak self] path in
      guard let self else { return }
      let connected = path.status == .satisfied
      DispatchQueue.main.async {
        if connected, !self.offlineCard.isHidden {
          self.reload()
        }
      }
    }
    pathMonitor.start(queue: monitorQueue)
  }

  // MARK: - Azioni

  @objc private func reloadFromPull() {
    reload()
  }

  @objc private func reloadFromOffline() {
    reload()
  }

  private func reload() {
    guard let url = URL(string: startURLString) else { return }
    offlineCard.isHidden = true
    webView.load(URLRequest(url: url))
  }

  private func showOffline() {
    offlineCard.isHidden = false
    view.bringSubviewToFront(offlineCard)
  }

  /// Il token delle notifiche di Apple, passato al sito quando la pagina è pronta.
  func receiveDeviceToken(_ token: Data) {
    let hex = token.map { String(format: "%02x", $0) }.joined()
    deviceTokenHex = hex
    deliverTokenIfPossible()
  }

  private func deliverTokenIfPossible() {
    guard pageIsReady, let hex = deviceTokenHex else { return }
    webView.evaluateJavaScript("window.dotinkApnsToken && window.dotinkApnsToken(\"\(hex)\");", completionHandler: nil)
  }

  private func isAllowed(_ url: URL) -> Bool {
    guard let host = url.host?.lowercased() else { return false }
    return allowedSuffixes.contains { host == $0 || host.hasSuffix(".\($0)") }
  }

  // MARK: - Ponte con il sito

  private static let bridgeScript = """
  (function () {
    if (window.dotinkNative) { return; }
    function send(message) {
      try { window.webkit.messageHandlers.dotink.postMessage(message); } catch (e) {}
    }
    window.dotinkNative = {
      isApp: true,
      share: function (url, text) { send({ action: 'share', url: url || '', text: text || '' }); },
      open: function (url) { send({ action: 'open', url: url || '' }); }
    };
    // Il nome del file che il sito sta per scaricare: arriva ad Apple con il nome giusto.
    document.addEventListener('click', function (event) {
      var node = event.target;
      while (node && node !== document) {
        if (node.tagName === 'A' && node.hasAttribute && node.hasAttribute('download')) {
          send({ action: 'downloadName', name: node.getAttribute('download') || '' });
          return;
        }
        node = node.parentNode;
      }
    }, true);
  })();
  """

  func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
    guard let body = message.body as? [String: Any],
          let action = body["action"] as? String else { return }

    switch action {
    case "share":
      var items: [Any] = []
      if let text = body["text"] as? String, !text.isEmpty { items.append(text) }
      if let string = body["url"] as? String, let url = URL(string: string) { items.append(url) }
      guard !items.isEmpty else { return }
      presentActivity(items: items, source: webView)

    case "open":
      guard let string = body["url"] as? String, let url = URL(string: string) else { return }
      UIApplication.shared.open(url)

    case "downloadName":
      pendingDownloadName = body["name"] as? String

    default:
      break
    }
  }

  private func presentActivity(items: [Any], source: UIView?) {
    let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
    if let source {
      activity.popoverPresentationController?.sourceView = source
      activity.popoverPresentationController?.sourceRect = CGRect(
        x: source.bounds.midX, y: source.bounds.maxY, width: 1, height: 1
      )
    }
    present(activity, animated: true)
  }
}

// MARK: - Navigazione

extension WebViewController: WKNavigationDelegate {

  func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
    progressView.isHidden = false
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    refreshControl.endRefreshing()
    progressView.isHidden = true
    offlineCard.isHidden = true
    pageIsReady = true
    deliverTokenIfPossible()
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    refreshControl.endRefreshing()
    progressView.isHidden = true
    if (error as NSError).code != NSURLErrorCancelled { showOffline() }
  }

  func webView(
    _ webView: WKWebView,
    didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    refreshControl.endRefreshing()
    progressView.isHidden = true
    if (error as NSError).code != NSURLErrorCancelled { showOffline() }
  }

  /// Un file richiesto dal sito: da qui in poi lo gestisce l'app, non il browser.
  func webView(
    _ webView: WKWebView,
    navigationAction: WKNavigationAction,
    didBecome download: WKDownload
  ) {
    download.delegate = self
  }

  func webView(
    _ webView: WKWebView,
    navigationResponse: WKNavigationResponse,
    didBecome download: WKDownload
  ) {
    download.delegate = self
  }

  func webView(
    _ webView: WKWebView,
    decidePolicyFor navigationAction: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    guard let url = navigationAction.request.url else {
      decisionHandler(.allow)
      return
    }

    let scheme = url.scheme?.lowercased() ?? ""

    if scheme == "http" || scheme == "https" {
      if isAllowed(url) {
        decisionHandler(.allow)
      } else {
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
      }
      return
    }

    if ["tel", "telprompt", "mailto", "sms", "whatsapp", "geo", "maps", "itms-apps"].contains(scheme) {
      UIApplication.shared.open(url)
      decisionHandler(.cancel)
      return
    }

    decisionHandler(.allow)
  }
}

// MARK: - File scaricati dal sito

extension WebViewController: WKDownloadDelegate {

  /// Dove finisce il file: la cartella «Download» dentro l'app, che si vede anche
  /// nell'app File del telefono.
  func download(
    _ download: WKDownload,
    decideDestinationUsing response: URLResponse,
    suggestedFilename: String,
    completionHandler: @escaping (URL?) -> Void
  ) {
    let folder = Self.downloadsFolder
    let name = downloadFileName(response: response, suggested: suggestedFilename)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let destination = Self.uniqueDestination(in: folder, named: name)
    downloadDestinations[ObjectIdentifier(download)] = destination
    completionHandler(destination)
  }

  func downloadDidFinish(_ download: WKDownload) {
    guard let url = downloadDestinations.removeValue(forKey: ObjectIdentifier(download)) else { return }
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.presentActivity(items: [url], source: self.webView)
    }
  }

  func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      let alert = UIAlertController(
        title: "Download non riuscito",
        message: "Il file non si è scaricato. Riprova.",
        preferredStyle: .alert
      )
      alert.addAction(UIAlertAction(title: "OK", style: .default))
      self.present(alert, animated: true)
    }
  }

  private static let downloadsFolder: URL = {
    let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
      ?? FileManager.default.temporaryDirectory
    return documents.appendingPathComponent("Download", isDirectory: true)
  }()

  /// Il nome scelto dal sito, altrimenti quello proposto da Apple, altrimenti dall'indirizzo.
  private func downloadFileName(response: URLResponse, suggested: String) -> String {
    let fromSite = pendingDownloadName
    pendingDownloadName = nil
    let candidates: [String?] = [
      fromSite,
      suggested,
      response.suggestedFilename,
      response.url?.lastPathComponent
    ]
    let name = candidates
      .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
      .first { !$0.isEmpty } ?? "download"
    return name
      .replacingOccurrences(of: "/", with: "-")
      .replacingOccurrences(of: "\\", with: "-")
      .replacingOccurrences(of: ":", with: "-")
  }

  private static func uniqueDestination(in folder: URL, named name: String) -> URL {
    var destination = folder.appendingPathComponent(name)
    let base = (name as NSString).deletingPathExtension
    let ext = (name as NSString).pathExtension
    var index = 2
    while FileManager.default.fileExists(atPath: destination.path) {
      let next = ext.isEmpty ? "\(base)-\(index)" : "\(base)-\(index).\(ext)"
      destination = folder.appendingPathComponent(next)
      index += 1
    }
    return destination
  }
}

// MARK: - Finestre e pannelli del sito

extension WebViewController: WKUIDelegate {

  func webView(
    _ webView: WKWebView,
    createWebViewWith configuration: WKWebViewConfiguration,
    for navigationAction: WKNavigationAction,
    windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    guard let url = navigationAction.request.url else { return nil }
    if isAllowed(url) {
      webView.load(URLRequest(url: url))
    } else {
      UIApplication.shared.open(url)
    }
    return nil
  }

  // Sotto iOS 18.4 il telefono apre da solo il suo pannello per allegare.
  @available(iOS 18.4, *)
  func webView(
    _ webView: WKWebView,
    runOpenPanelWith parameters: WKOpenPanelParameters,
    initiatedByFrame frame: WKFrameInfo,
    completionHandler: @escaping ([URL]?) -> Void
  ) {
    openPanelCompletion = completionHandler

    let sheet = UIAlertController(title: "Allega", message: nil, preferredStyle: .actionSheet)

    if UIImagePickerController.isSourceTypeAvailable(.camera) {
      sheet.addAction(UIAlertAction(title: "Fotocamera", style: .default) { [weak self] _ in
        self?.presentCamera()
      })
    }

    sheet.addAction(UIAlertAction(title: "Galleria", style: .default) { [weak self] _ in
      self?.presentGallery(allowsMultiple: parameters.allowsMultipleSelection)
    })

    sheet.addAction(UIAlertAction(title: "File", style: .default) { [weak self] _ in
      self?.presentFiles(allowsMultiple: parameters.allowsMultipleSelection)
    })

    sheet.addAction(UIAlertAction(title: "Annulla", style: .cancel) { [weak self] _ in
      self?.finishOpenPanel(nil)
    })

    sheet.popoverPresentationController?.sourceView = webView
    sheet.popoverPresentationController?.sourceRect = CGRect(
      x: webView.bounds.midX, y: webView.bounds.maxY, width: 1, height: 1
    )
    present(sheet, animated: true)
  }

  private func finishOpenPanel(_ urls: [URL]?) {
    let completion = openPanelCompletion
    openPanelCompletion = nil
    completion?(urls)
  }

  private func presentCamera() {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.mediaTypes = [UTType.image.identifier]
    picker.delegate = self
    present(picker, animated: true)
  }

  private func presentGallery(allowsMultiple: Bool) {
    var configuration = PHPickerConfiguration()
    configuration.filter = .images
    configuration.selectionLimit = allowsMultiple ? 0 : 1
    let picker = PHPickerViewController(configuration: configuration)
    picker.delegate = self
    present(picker, animated: true)
  }

  private func presentFiles(allowsMultiple: Bool) {
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.item], asCopy: true)
    picker.allowsMultipleSelection = allowsMultiple
    picker.delegate = self
    present(picker, animated: true)
  }

  private func write(image: UIImage, name: String) -> URL? {
    guard let data = image.jpegData(compressionQuality: 0.9) else { return nil }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
    do {
      try data.write(to: url)
      return url
    } catch {
      return nil
    }
  }
}

// MARK: - Scelta degli allegati

extension WebViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {

  func imagePickerController(
    _ picker: UIImagePickerController,
    didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
  ) {
    picker.dismiss(animated: true)
    guard let image = info[.originalImage] as? UIImage,
          let url = write(image: image, name: "foto-\(UUID().uuidString).jpg") else {
      finishOpenPanel(nil)
      return
    }
    finishOpenPanel([url])
  }

  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true)
    finishOpenPanel(nil)
  }
}

extension WebViewController: PHPickerViewControllerDelegate {

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard !results.isEmpty else {
      finishOpenPanel(nil)
      return
    }

    let group = DispatchGroup()
    var urls: [URL] = []
    let lock = NSLock()

    for result in results {
      guard result.itemProvider.canLoadObject(ofClass: UIImage.self) else { continue }
      group.enter()
      result.itemProvider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
        defer { group.leave() }
        guard let self, let image = object as? UIImage,
              let url = self.write(image: image, name: "galleria-\(UUID().uuidString).jpg") else { return }
        lock.lock()
        urls.append(url)
        lock.unlock()
      }
    }

    group.notify(queue: .main) { [weak self] in
      self?.finishOpenPanel(urls.isEmpty ? nil : urls)
    }
  }
}

extension WebViewController: UIDocumentPickerDelegate {

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    finishOpenPanel(urls.isEmpty ? nil : urls)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finishOpenPanel(nil)
  }
}
