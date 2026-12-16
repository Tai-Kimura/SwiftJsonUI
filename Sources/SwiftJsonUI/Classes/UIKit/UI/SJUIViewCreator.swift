//
//  SJUIViewCreator.swift
//  SwiftJsonUI
//  Created by Taichiro Kimura on 2015/12/26.

import UIKit
import WebKit

open class SJUIViewCreator:NSObject {
    private static let systemFontString = "SJUI_System_Font"
    nonisolated(unsafe) public static var defaultFont = SJUIViewCreator.systemFontString
    nonisolated(unsafe) public static var defaultFontColor = UIColor.black
    nonisolated(unsafe) public static var defaultHintColor = UIColor.lightGray
    nonisolated(unsafe) public static var defaultFontSize: CGFloat = 14.0
    nonisolated(unsafe) public static var findColorFunc: (((Any)) -> UIColor?)?
    
    nonisolated(unsafe) private static var styleCache = [String:JSON]()

    /// Current JSON file name prefix for localized string key resolution
    /// e.g., "chat" for chat.json, "message_cell" for chat/message_cell.json
    nonisolated(unsafe) public static var currentFilePrefix: String?
    
    // Directory name configuration
    nonisolated(unsafe) public static var layoutsDirectoryName = "Layouts"
    nonisolated(unsafe) public static var stylesDirectoryName = "Styles"
    nonisolated(unsafe) public static var scriptsDirectoryName = "Scripts"
    
    // Configuration loading
    nonisolated(unsafe) private static var isConfigLoaded = false
    
    private static func loadConfigurationIfNeeded() {
        guard !isConfigLoaded else { return }
        isConfigLoaded = true
        
        // Try to load sjui.config.json from bundle
        if let configPath = Bundle.main.path(forResource: "sjui.config", ofType: "json") {
            do {
                let jsonString = try String(contentsOfFile: configPath, encoding: .utf8)
                let configJson = try JSON(data: jsonString.data(using: .utf8)!)
                
                // Load directory names from config
                if let layoutsDir = configJson["layouts_directory"].string {
                    layoutsDirectoryName = layoutsDir
                    Logger.debug("[SwiftJsonUI] Loaded layouts_directory from config: \(layoutsDir)")
                }
                
                if let stylesDir = configJson["styles_directory"].string {
                    stylesDirectoryName = stylesDir
                    Logger.debug("[SwiftJsonUI] Loaded styles_directory from config: \(stylesDir)")
                }
                
                if let scriptsDir = configJson["scripts_directory"].string {
                    scriptsDirectoryName = scriptsDir
                    Logger.debug("[SwiftJsonUI] Loaded scripts_directory from config: \(scriptsDir)")
                }
                
                Logger.debug("[SwiftJsonUI] Configuration loaded from sjui.config.json")
            } catch {
                Logger.debug("[SwiftJsonUI] Failed to load sjui.config.json: \(error)")
            }
        } else {
            Logger.debug("[SwiftJsonUI] sjui.config.json not found in bundle, using default directories")
        }
    }
    
    @MainActor
    @discardableResult open class func createView(_ path: String, target: ViewHolder, onView view: UIView? = nil) -> UIView? {
        loadConfigurationIfNeeded()
        // Set file prefix for localized string key resolution
        // e.g., "chat/message_cell" -> "message_cell", "chat" -> "chat"
        let fileBaseName = (path as NSString).lastPathComponent.replacingOccurrences(of: ".json", with: "")
        currentFilePrefix = fileBaseName.replacingOccurrences(of: "[^a-z0-9]", with: "_", options: .regularExpression)
        let url = getURL(path: path)
        
        do {
            let jsonString = try String(contentsOfFile: url, encoding: String.Encoding.utf8)
            let enc:String.Encoding = String.Encoding.utf8
            let json = try JSON(data: jsonString.data(using: enc)!)
            
            let parentView:UIView
            if view != nil {
                parentView = view!
            } else if let v = getOnView(target: target) {
                parentView = v
            } else {
                return createView(json, parentView: nil, target: target, views: &target._views, isRootView: true, bindingId: nil)
            }
            return createView(json, parentView: parentView, target: target, views: &target._views, isRootView: true, bindingId: nil)
        } catch let error {
            return createErrorView("\(error)")
        }

    }

    @MainActor
    open class func getOnView(target: ViewHolder) -> UIView? {
        if let viewController = target as? UIViewController {
            return viewController.view
        }
        return nil
    }
    
    @MainActor
    open class func createErrorView(_ text:String = "JSONの形式が正しくありません") -> UIView {
        // An error view is added to a host view; sizing it to the display makes it
        // overhang in Split View. Follow the superview instead.
        let view = UIView(frame: SJUIWindowMetrics.bounds())
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let label = UILabel(frame: CGRect(x: 0,y: 0,width: 100,height: 20.0))
        label.translatesAutoresizingMaskIntoConstraints = false
        label.textAlignment = NSTextAlignment.center
        label.text = text
        label.preferredMaxLayoutWidth = max(0, SJUIWindowMetrics.bounds().width - 40.0)
        label.autoresizingMask = [.flexibleWidth]
        label.center = view.center
        view.addSubview(label)
        NSLayoutConstraint.activate([NSLayoutConstraint(item: label, attribute: .left, relatedBy: .equal, toItem: view, attribute: .left, multiplier: 1.0, constant: 0)])
        NSLayoutConstraint.activate([NSLayoutConstraint(item: label, attribute: .right, relatedBy: .equal, toItem: view, attribute: .right, multiplier: 1.0, constant: 0)])
        NSLayoutConstraint.activate([NSLayoutConstraint(item: label, attribute: .height, relatedBy: .equal, toItem: view, attribute: .height, multiplier: 1.0, constant: 0)])
        label.sizeToFit()
        return view
    }
    
    private class func findResourceInBundle(name: String, directory: String, fileType: String = "json") -> String? {
        // Check if the name contains a path separator (subdirectory)
        if name.contains("/") {
            // Split the path to get subdirectory and filename
            let components = name.split(separator: "/")
            let fileName = String(components.last ?? "")
            let subPath = components.dropLast().joined(separator: "/")
            let fullSubdirectory = "\(directory)/\(subPath)"
            
            // Try with full subdirectory path
            if let url = Bundle.main.url(forResource: fileName, withExtension: fileType, subdirectory: fullSubdirectory) {
                return url.path
            }
            
            // Try with path(forResource:ofType:inDirectory:)
            if let pathWithDir = Bundle.main.path(forResource: fileName, ofType: fileType, inDirectory: fullSubdirectory) {
                return pathWithDir
            }
        }
        
        // Try using url(forResource:withExtension:subdirectory:) for simple names
        if let url = Bundle.main.url(forResource: name, withExtension: fileType, subdirectory: directory) {
            return url.path
        }
        
        // Fallback to path(forResource:ofType:inDirectory:)
        if let pathWithDir = Bundle.main.path(forResource: name, ofType: fileType, inDirectory: directory) {
            return pathWithDir
        }
        
        // Final fallback without directory (for Synchronized projects)
        if let pathWithoutDir = Bundle.main.path(forResource: name, ofType: fileType) {
            return pathWithoutDir
        }
        
        return nil
    }
    
    open class func getURL(path: String) -> String {
        loadConfigurationIfNeeded()
        #if DEBUG
        return getLayoutFileDirPath() + "/\(path).json"
        #else
        if let foundPath = findResourceInBundle(name: path, directory: layoutsDirectoryName) {
            return foundPath
        }
        Logger.debug("[SwiftJsonUI] Warning: Layout file '\(path).json' not found")
        return ""
        #endif
    }
    
    open class func getStyleURL(path: String) -> String {
        loadConfigurationIfNeeded()
        #if DEBUG
        let cachePath = getStyleFileDirPath() + "/\(path).json"
        // Check if file exists in cache first
        if FileManager.default.fileExists(atPath: cachePath) {
            return cachePath
        }
        // Fall through to bundle loading if not in cache
        #endif
        
        if let foundPath = findResourceInBundle(name: path, directory: stylesDirectoryName) {
            return foundPath
        }
        Logger.debug("[SwiftJsonUI] Warning: Style file '\(path).json' not found")
        return ""
    }
    
    open class func getScriptURL(path: String) -> String {
        #if DEBUG
        return getScriptFileDirPath() + "/\(path).js"
        #else
        if let foundPath = findResourceInBundle(name: path, directory: scriptsDirectoryName, fileType: "js") {
            return foundPath
        }
        Logger.debug("[SwiftJsonUI] Warning: Script file '\(path).js' not found")
        return ""
        #endif
    }
    
    @MainActor
    @discardableResult open class func createView(_ json: JSON, parentView: UIView!, target: Any, views: inout [String: UIView], isRootView: Bool, bindingId: String? = nil) -> UIView {
        var attr = json
        
        // Log when processing JSON (only in DEBUG)
        if let includeValue = attr["include"].string {
            let bindingContext = bindingId != nil ? " (binding_id: \(bindingId!))" : ""
            Logger.debug("[SwiftJsonUI] Processing include: '\(includeValue)'\(bindingContext)")
        }
        
        if let include = attr["include"].string {
            // Check for binding_id (or id as binding_id) and combine with parent bindingId
            var currentBindingId = bindingId
            // Use 'id' as binding_id if 'binding_id' is not present
            if let newBindingId = attr["binding_id"].string ?? attr["id"].string {
                let camelCaseBindingId = convertBindingIdToCamelCase(newBindingId)
                if let parentBindingId = bindingId {
                    // Combine parent and new binding_id for nested includes
                    currentBindingId = "\(parentBindingId)_\(camelCaseBindingId)"
                } else {
                    currentBindingId = camelCaseBindingId
                }
            }
            
            // サブディレクトリを考慮してpartialファイルを探す
            var url: String
            if include.contains("/") {
                // サブディレクトリがある場合: "common/header" → "common/_header"
                let components = include.split(separator: "/", omittingEmptySubsequences: true)
                if components.count > 1 {
                    let directory = components.dropLast().joined(separator: "/")
                    let filename = String(components.last!)
                    url = getURL(path: "\(directory)/_\(filename)")
                } else {
                    // 不正なパスの場合はそのまま処理
                    url = getURL(path: "_\(include)")
                }
            } else {
                // サブディレクトリがない場合: "header" → "_header"
                url = getURL(path: "_\(include)")
            }
            
            Logger.debug("[SwiftJsonUI] Looking for file at: '\(url)'")
            let fileExists = FileManager.default.fileExists(atPath: url)
            Logger.debug("[SwiftJsonUI] File exists: \(fileExists)")
            
            if !fileExists {
                url = getURL(path: include)
                Logger.debug("[SwiftJsonUI] Trying alternative path: '\(url)'")
                let altFileExists = FileManager.default.fileExists(atPath: url)
                Logger.debug("[SwiftJsonUI] Alternative file exists: \(altFileExists)")
            }
            
            do {
                var jsonString = try String(contentsOfFile: url, encoding: String.Encoding.utf8)
                if let variables = attr["variables"].dictionary {
                    Logger.debug("[SwiftJsonUI] Variables replacement for include '\(include)':")
                    for (key, value) in variables {
                        if let string = value.string {
                            Logger.debug("[SwiftJsonUI]   \(key) -> \(string)")
                            if key.starts(with: "@@") {
                                jsonString = jsonString.replacingOccurrences(of:"\(key)", with: "\(string)")
                            } else {
                                jsonString = jsonString.replacingOccurrences(of:"\"\(key)\"", with: "\"\(string)\"")
                            }
                        } else if let int = value.int {
                            jsonString = jsonString.replacingOccurrences(of: "\"\(key)\"", with: "\(int)")
                        } else if let float = value.cgFloat {
                            jsonString = jsonString.replacingOccurrences(of: "\"\(key)\"", with: "\(float)")
                        } else if let bool = value.bool {
                            jsonString = jsonString.replacingOccurrences(of: "\"\(key)\"", with: "\(bool)")
                        }
                    }
                }
                let enc:String.Encoding = String.Encoding.utf8
                let json = try JSON(data: jsonString.data(using: enc)!)
                // Debug: Check if label attribute was replaced
                if include == "search_condition_row" {
                    Logger.debug("[SwiftJsonUI] After variable replacement, JSON contains 'label': \(jsonString.contains("\"label\""))")
                    if let labelRange = jsonString.range(of: "\"label\":") {
                        let startIndex = labelRange.upperBound
                        let endIndex = jsonString.index(startIndex, offsetBy: min(80, jsonString.distance(from: startIndex, to: jsonString.endIndex)))
                        Logger.debug("[SwiftJsonUI] label value area: \(jsonString[startIndex..<endIndex])")
                    }
                }
                return createView(json, parentView: parentView, target: target, views: &views, isRootView: false, bindingId: currentBindingId)
            } catch let error {
                return createErrorView("Include error for '\(include)': \(error)")
            }
        }
        
        if let style = attr["style"].string {
            do {
                if let cachedStyle = styleCache[style] {
                    Logger.debug("[SwiftJsonUI] Using cached style: \(style)")
                    let originalAttr = attr
                    // Style as base, original attributes override
                    attr = try cachedStyle.merged(with: attr)
                    Logger.debug("[SwiftJsonUI] After merging cached style - original id: \(originalAttr["id"]), merged id: \(attr["id"])")
                } else {
                    let url = getStyleURL(path: style)
                    Logger.debug("[SwiftJsonUI] Loading style '\(style)' from: \(url)")
                    let jsonString = try String(contentsOfFile: url, encoding: String.Encoding.utf8)
                    let enc:String.Encoding = String.Encoding.utf8
                    let jsonStyle = try JSON(data: jsonString.data(using: enc)!)
                    Logger.debug("[SwiftJsonUI] Style '\(style)' content has id: \(jsonStyle["id"])")
                    styleCache[style] = jsonStyle
                    let originalAttr = attr
                    // Style as base, original attributes override
                    attr = try jsonStyle.merged(with: attr)
                    Logger.debug("[SwiftJsonUI] After merging style - original id: \(originalAttr["id"]), merged id: \(attr["id"])")
                }
            } catch let error {
                Logger.debug("[SwiftJsonUI] Error loading style '\(style)': \(error)")
                return createErrorView("\(error)")
            }
        }
        
        guard let view = getViewFromJSON(attr: attr, target: target, views: &views) else {
            return createErrorView()
        }
        if let userInteractionEnabled = attr["userInteractionEnabled"].bool {
            view.isUserInteractionEnabled = userInteractionEnabled
        }
        if let compressHorizontal = attr["compressHorizontal"].string {
            switch compressHorizontal {
            case "Required":
                view.setContentCompressionResistancePriority(UILayoutPriority.required, for: .horizontal)
            case "High":
                view.setContentCompressionResistancePriority(UILayoutPriority.defaultHigh, for: .horizontal)
            case "Low":
                view.setContentCompressionResistancePriority(UILayoutPriority.defaultLow, for: .horizontal)
            case "Fit":
                view.setContentCompressionResistancePriority(UILayoutPriority.fittingSizeLevel, for: .horizontal)
            default:
                break
            }
        } else if let compressHorizontal = attr["compressHorizontal"].float {
            view.setContentCompressionResistancePriority(UILayoutPriority(rawValue: compressHorizontal), for: .horizontal)
        }
        
        if let compressVertical = attr["compressVertical"].string {
            switch compressVertical {
            case "Required":
                view.setContentCompressionResistancePriority(UILayoutPriority.required, for: .vertical)
            case "High":
                view.setContentCompressionResistancePriority(UILayoutPriority.defaultHigh, for: .vertical)
            case "Low":
                view.setContentCompressionResistancePriority(UILayoutPriority.defaultLow, for: .vertical)
            case "Fit":
                view.setContentCompressionResistancePriority(UILayoutPriority.fittingSizeLevel, for: .vertical)
            default:
                break
            }
        } else if let compressVertical = attr["compressVertical"].float {
            view.setContentCompressionResistancePriority(UILayoutPriority(rawValue: compressVertical), for: .vertical)
        }
        
        if let hugHorizontal = attr["hugHorizontal"].string {
            switch hugHorizontal {
            case "Required":
                view.setContentHuggingPriority(UILayoutPriority.required, for: .horizontal)
            case "High":
                view.setContentHuggingPriority(UILayoutPriority.defaultHigh, for: .horizontal)
            case "Low":
                view.setContentHuggingPriority(UILayoutPriority.defaultLow, for: .horizontal)
            case "Fit":
                view.setContentHuggingPriority(UILayoutPriority.fittingSizeLevel, for: .horizontal)
            default:
                break
            }
        } else if let hugHorizontal = attr["hugHorizontal"].float {
            view.setContentHuggingPriority(UILayoutPriority(rawValue: hugHorizontal), for: .horizontal)
        }
        
        if let hugVertical = attr["hugVertical"].string {
            switch hugVertical {
            case "Required":
                view.setContentHuggingPriority(UILayoutPriority.required, for: .vertical)
            case "High":
                view.setContentHuggingPriority(UILayoutPriority.defaultHigh, for: .vertical)
            case "Low":
                view.setContentHuggingPriority(UILayoutPriority.defaultLow, for: .vertical)
            case "Fit":
                view.setContentHuggingPriority(UILayoutPriority.fittingSizeLevel, for: .vertical)
            default:
                break
            }
        } else if let hugVertical = attr["hugVertical"].float {
            view.setContentHuggingPriority(UILayoutPriority(rawValue: hugVertical), for: .vertical)
        }
        
        if let tag = attr["tag"].int {
            view.tag = tag
        }
        
        if let shadow = attr["shadow"].string {
            let shadowParam = shadow.components(separatedBy: "|")
            if shadowParam.count == 5 {
                view.layer.shadowColor = UIColor.colorWithHexString(shadowParam[0]).cgColor
                if let offsetX = NumberFormatter().number(from: shadowParam[1]), let offsetY = NumberFormatter().number(from: shadowParam[2]) {
                    view.layer.shadowOffset = CGSize(width: CGFloat(truncating: offsetX), height: CGFloat(truncating: offsetY))
                }
                
                if let opacity = NumberFormatter().number(from: shadowParam[3]) {
                    view.layer.shadowOpacity = Float(truncating: opacity)
                }
                
                if let radius = NumberFormatter().number(from: shadowParam[4]) {
                    view.layer.shadowRadius = CGFloat(truncating: radius)
                }
            }
        } else if !attr["shadow"].isEmpty {
            let shadow = attr["shadow"]
            if let color = UIColor.findColorByJSON(attr: shadow["color"]) {
                view.layer.shadowColor = color.cgColor
            }
            if let offsetX = shadow["offsetX"].cgFloat, let offsetY = shadow["offsetY"].cgFloat {
                view.layer.shadowOffset = CGSize(width: offsetX, height: offsetY)
            }
            
            if let opacity = shadow["opacity"].float {
                view.layer.shadowOpacity = opacity
            }
            
            if let radius = shadow["radius"].cgFloat {
                view.layer.shadowRadius = radius
            }
        }
        if let background = UIColor.findColorByJSON(attr: attr["background"]) {
            view.defaultBackgroundColor = background
            if attr["enabled"].bool ?? true || UIColor.findColorByJSON(attr: attr["disabledBackground"]) == nil {
                view.backgroundColor = background
            }
        }
        if let background = UIColor.findColorByJSON(attr: attr["tapBackground"]) {
            view.tapBackgroundColor = background
        }
        if let cornerRadius = attr["cornerRadius"].cgFloat {
            view.layer.cornerRadius = cornerRadius
        }
        
        if let borderColor = UIColor.findColorByJSON(attr: attr["borderColor"]) {
            let borderWidth = attr["borderWidth"].cgFloatValue
            let borderStyle = attr["borderStyle"].string ?? "solid"
            let cornerRadius = attr["cornerRadius"].cgFloat ?? 0
            view.applyBorder(color: borderColor, width: borderWidth, style: borderStyle, cornerRadius: cornerRadius)
        } else if let borderWidth = attr["borderWidth"].cgFloat {
            view.layer.borderWidth = borderWidth
        }
        if let clip = attr["clipToBounds"].bool {
            view.clipsToBounds = clip
        }
        if let rect = attr["rect"].arrayObject as? [CGFloat] {
            view.translatesAutoresizingMaskIntoConstraints = true
            view.frame = CGRect(x: rect[0], y: rect[1], width: rect[2], height: rect[3])
        } else {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.autoresizingMask = UIView.AutoresizingMask()
        }
        view.isHidden = attr["hidden"].boolValue
        if let alpha = attr["alpha"].cgFloat ?? attr["opacity"].cgFloat {
            view.alpha = alpha
        }
        
        if let id = attr["id"].string {
            let actualId = bindingId != nil ? "\(bindingId!)_\(id)" : id
            
            // Check for duplicate view ID and log warning
            if let existingView = views[actualId] {
                let bindingContext = bindingId != nil ? " (current binding_id: \(bindingId!))" : ""
                Logger.debug("[SwiftJsonUI] Warning: Duplicate view ID '\(actualId)' detected\(bindingContext). Previous view will be replaced.")
                // Remove the existing view from its parent to avoid orphaned views
                if existingView.superview != nil {
                    Logger.debug("[SwiftJsonUI] Removing existing view with ID '\(actualId)' from superview")
                    existingView.removeFromSuperview()
                }
            }
            
            views[actualId] = view
            view.viewId = actualId
            view.accessibilityIdentifier = actualId  // For UI testing with XCUITest
            view.propertyName = id.toCamel()  // propertyName is original ID without prefix
        }
        if let propertyName = attr["propertyName"].string {
            view.propertyName = propertyName
        }
        if let binding = attr["binding"].string {
            view.binding = binding
        } else if let bindingSet = attr["binding"].dictionaryObject as? [String:String] {
            view.bindingSet = bindingSet
        }
        
        if parentView != nil {
            if let indexBelow = attr["indexBelow"].string, let aboveView = views[indexBelow] {
                parentView.insertSubview(view, belowSubview: aboveView)
            } else if let indexAbove = attr["indexAbove"].string, let belowView = views[indexAbove] {
                parentView.insertSubview(view, aboveSubview: belowView)
            } else {
                parentView.addSubview(view)
            }
        }
        let width: CGFloat? = UILayoutConstraintInfo.sizeFrom(attr: attr["width"])
        // Skip fixed height constraint when flexible is true (TextView auto-expands)
        let height: CGFloat? = attr["flexible"].bool == true ? nil : UILayoutConstraintInfo.sizeFrom(attr: attr["height"])
        let viewPaddings: [CGFloat?] = UILayoutConstraintInfo.paddingsFrom(attr: attr)
        let viewMargins: [CGFloat?] = UILayoutConstraintInfo.marginsFrom(attr: attr)
        // Support gravity as array, string, or pipe-separated string
        let parsedGravities: [String]? = {
            let raw: [String]
            if let arr = attr["gravity"].arrayObject as? [String] {
                raw = arr
            } else if let str = attr["gravity"].string {
                raw = str.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            } else {
                return nil
            }
            // Expand "center" to ["centerVertical", "centerHorizontal"]
            return raw.flatMap { value -> [String] in
                if value == "center" {
                    return ["centerVertical", "centerHorizontal"]
                }
                return [value]
            }
        }()
        let constraintInfo = UILayoutConstraintInfo(toView:views[attr["toView"].stringValue], paddingLeft: viewPaddings[1], paddingRight: viewPaddings[3], paddingTop: viewPaddings[0], paddingBottom: viewPaddings[2], leftPadding: attr["leftPadding"].cgFloat, rightPadding: attr["rightPadding"].cgFloat, topPadding: attr["topPadding"].cgFloat, bottomPadding: attr["bottomPadding"].cgFloat, minLeftPadding: attr["minLeftPadding"].cgFloat, minRightPadding: attr["minRightPadding"].cgFloat, minTopPadding: attr["minTopPadding"].cgFloat, minBottomPadding: attr["minBottomPadding"].cgFloat, maxLeftPadding: attr["maxLeftPadding"].cgFloat, maxRightPadding: attr["maxRightPadding"].cgFloat, maxTopPadding: attr["maxTopPadding"].cgFloat, maxBottomPadding: attr["maxBottomPadding"].cgFloat, leftMargin: viewMargins[1], rightMargin: viewMargins[3], topMargin: viewMargins[0], bottomMargin: viewMargins[2], minLeftMargin: attr["minLeftMargin"].cgFloat, minRightMargin: attr["minRightMargin"].cgFloat, minTopMargin: attr["minTopMargin"].cgFloat, minBottomMargin: attr["minBottomMargin"].cgFloat, maxLeftMargin: attr["maxLeftMargin"].cgFloat, maxRightMargin: attr["maxRightMargin"].cgFloat, maxTopMargin: attr["maxTopMargin"].cgFloat, maxBottomMargin: attr["maxBottomMargin"].cgFloat, centerVertical: attr["centerVertical"].bool, centerHorizontal: attr["centerHorizontal"].bool, centerInParent: attr["centerInParent"].bool, alignTop: attr["alignTop"].bool, alignBottom: attr["alignBottom"].bool, alignLeft: attr["alignLeft"].bool, alignRight: attr["alignRight"].bool, alignTopToView: attr["alignTopToView"].bool,alignBottomToView: attr["alignBottomToView"].bool, alignLeftToView: attr["alignLeftToView"].bool, alignRightToView: attr["alignRightToView"].bool, alignCenterVerticalToView: attr["alignCenterVerticalToView"].bool, alignCenterHorizontalToView: attr["alignCenterHorizontalToView"].bool, alignTopOfView: views[attr["alignTopOfView"].stringValue], alignBottomOfView: views[attr["alignBottomOfView"].stringValue], alignLeftOfView: views[attr["alignLeftOfView"].stringValue], alignRightOfView: views[attr["alignRightOfView"].stringValue], alignTopView: views[attr["alignTopView"].stringValue], alignBottomView: views[attr["alignBottomView"].stringValue], alignLeftView: views[attr["alignLeftView"].stringValue], alignRightView: views[attr["alignRightView"].stringValue], alignCenterVerticalView: views[attr["alignCenterVerticalView"].stringValue], alignCenterHorizontalView: views[attr["alignCenterHorizontalView"].stringValue], width: width, height: height, minWidth: attr["minWidth"].cgFloat, minHeight: attr["minHeight"].cgFloat, maxWidth: attr["maxWidth"].cgFloat, maxHeight: attr["maxHeight"].cgFloat, widthWeight: attr["widthWeight"].cgFloat, heightWeight: attr["heightWeight"].cgFloat, aspectWidth: attr["aspectWidth"].cgFloat, aspectHeight: attr["aspectHeight"].cgFloat, maxWidthWeight: attr["maxWidthWeight"].cgFloat, maxHeightWeight: attr["maxHeightWeight"].cgFloat, minWidthWeight: attr["minWidthWeight"].cgFloat, minHeightWeight: attr["minHeightWeight"].cgFloat, weight: attr["weight"].cgFloat, gravities: parsedGravities, superview: view.superview)
        constraintInfo.attr = attr
        view.constraintInfo = constraintInfo
        if #available(iOS 11.0, *) {
            if attr["type"].stringValue == "SafeAreaView" {
                if let view = view as? SJUIView, let safeAreaInsets = UIApplication.shared.delegate?.window??.safeAreaInsets {
                    let insets = (attr["safeAreaInsetPositions"].arrayObject as? [String]) ?? ["all"]
                    view.applySafeAreaInsets(safeAreaInsets: safeAreaInsets, insets: insets)
                }
            }
        }
        // Support both 'child' and 'children' keys
        let children = attr["child"].array ?? attr["children"].array
        if let children = children {
            
            for child in children {
                createView(child, parentView: view, target: target, views: &views, isRootView: false, bindingId: bindingId)
            }
            var prevView: UIView? = nil
            for subview in view.subviews {
                if subview.constraintInfo != nil {
                    subview.constraintInfo?.findRelatedViews(views: views)
                    subview.constraintInfo?.attr = nil
                    UIViewDisposure.applyConstraint(onView: subview, toConstraintInfo: &subview.constraintInfo!)
                    subview.constraintInfo?.nextToView = prevView
                    prevView = subview
                    subview.isActiveForConstraint = true
                }
            }
        } else if let iconLabel = view as? SJUILabelWithIcon {
            var prevView: UIView? = nil
            for subview in iconLabel.subviews {
                if subview.constraintInfo != nil {
                    UIViewDisposure.applyConstraint(onView: subview, toConstraintInfo: &subview.constraintInfo!)
                    subview.constraintInfo?.nextToView = prevView
                    prevView = subview
                    subview.isActiveForConstraint = true
                }
            }
        }
        if isRootView {
            UIViewDisposure.applyConstraint(onView: view, toConstraintInfo: &view.constraintInfo!)
            view.isActiveForConstraint = true
        }
        if let v = attr["visibility"].string, let visibility = SJUIView.Visibility(rawValue: v) {
            view.visibility = visibility
        } else if attr["hidden"].boolValue {
            view.visibility = .invisible
        }
        setLegacyWrapContent(on: view, attr: attr, views: views)
        setScripts(view: view, attr:  attr, target: target)
        return view
    }
    
    private class func setLegacyWrapContent(on view: UIView, attr: JSON, views: [String:UIView]) {
        if attr["wrapContent"].boolValue {
            var paddings:[CGFloat] = [0,0,25.0,0]
            var edgeInsets = [CGFloat]()
            if let paddingStr = attr["innerPadding"].string {
                let paddingStars = paddingStr.components(separatedBy: "|")
                for p in paddingStars {
                    if let n = NumberFormatter().number(from: p) {
                        edgeInsets.append(CGFloat(truncating: n))
                    }
                }
            } else if let padding = UILayoutConstraintInfo.lengthsFrom(attr: attr["innerPadding"]) {
                edgeInsets = padding
            }
            
            switch (edgeInsets.count) {
            case 0:
                break
            case 1:
                paddings = [edgeInsets[0], edgeInsets[0], edgeInsets[0], edgeInsets[0]]
            case 2:
                paddings = [edgeInsets[0], edgeInsets[1], edgeInsets[0], edgeInsets[1]]
            case 3:
                paddings = [edgeInsets[0], edgeInsets[1], edgeInsets[2], edgeInsets[1]]
            default:
                paddings = [edgeInsets[0], edgeInsets[1], edgeInsets[2], edgeInsets[3]]
            }
            
            if let keyBottomView = attr["keyBottomView"].string {
                let keyViews = keyBottomView.components(separatedBy: ",")
                for keyView in keyViews {
                    if let v = views[keyView] {
                        NSLayoutConstraint.activate([NSLayoutConstraint(item: view, attribute: .bottom, relatedBy: NSLayoutConstraint.Relation.greaterThanOrEqual, toItem: v, attribute: .bottom, multiplier: 1.0, constant: (paddings[2] + (v.constraintInfo?.bottomMargin ?? 0)))])
                    }
                }
            } else if let keyViews = attr["keyBottomView"].arrayObject as? [String] {
                for keyView in keyViews {
                    if let v = views[keyView] {
                        NSLayoutConstraint.activate([NSLayoutConstraint(item: view, attribute: .bottom, relatedBy: NSLayoutConstraint.Relation.greaterThanOrEqual, toItem: v, attribute: .bottom, multiplier: 1.0, constant: (paddings[2] + (v.constraintInfo?.bottomMargin ?? 0)))])
                    }
                }
            }
            
            if let keyTopView = attr["keyTopView"].string {
                let keyViews = keyTopView.components(separatedBy: ",")
                for keyView in keyViews {
                    if let v = views[keyView] {
                        NSLayoutConstraint.activate([NSLayoutConstraint(item: view, attribute: .top, relatedBy: NSLayoutConstraint.Relation.lessThanOrEqual, toItem: v, attribute: .top, multiplier: 1.0, constant: -paddings[0])])
                    }
                }
            } else if let keyViews = attr["keyTopView"].arrayObject as? [String] {
                for keyView in keyViews {
                    if let v = views[keyView] {
                        NSLayoutConstraint.activate([NSLayoutConstraint(item: view, attribute: .top, relatedBy: NSLayoutConstraint.Relation.equal, toItem: v, attribute: .top, multiplier: 1.0, constant: -paddings[0])])
                    }
                }
            }
            
            if let keyLeftView = attr["keyLeftView"].string {
                let keyViews = keyLeftView.components(separatedBy: ",")
                for keyView in keyViews {
                    if let v = views[keyView] {
                        NSLayoutConstraint.activate([NSLayoutConstraint(item: view, attribute: .left, relatedBy: NSLayoutConstraint.Relation.lessThanOrEqual, toItem: v, attribute: .left, multiplier: 1.0, constant: -(paddings[1] + (v.constraintInfo?.leftMargin ?? 0)))])
                    }
                }
            } else if let keyViews = attr["keyLeftView"].arrayObject as? [String] {
                for keyView in keyViews {
                    if let v = views[keyView] {
                        NSLayoutConstraint.activate([NSLayoutConstraint(item: view, attribute: .left, relatedBy: NSLayoutConstraint.Relation.lessThanOrEqual, toItem: v, attribute: .left, multiplier: 1.0, constant: -(paddings[1] + (v.constraintInfo?.leftMargin ?? 0)))])
                    }
                }
            }
            
            if let keyRightView = attr["keyRightView"].string {
                let keyViews = keyRightView.components(separatedBy: ",")
                for keyView in keyViews {
                    if let v = views[keyView] {
                        NSLayoutConstraint.activate([NSLayoutConstraint(item: view, attribute: .right, relatedBy: NSLayoutConstraint.Relation.greaterThanOrEqual, toItem: v, attribute: .right, multiplier: 1.0, constant: (paddings[3] + (v.constraintInfo?.rightMargin ?? 0)))])
                    }
                }
            } else if let keyViews = attr["keyRightView"].arrayObject as? [String] {
                for keyView in keyViews {
                    if let v = views[keyView] {
                        NSLayoutConstraint.activate([NSLayoutConstraint(item: view, attribute: .right, relatedBy: NSLayoutConstraint.Relation.greaterThanOrEqual, toItem: v, attribute: .right, multiplier: 1.0, constant: (paddings[3] + (v.constraintInfo?.rightMargin ?? 0)))])
                    }
                }
            }
        }
    }
    
    private class func setScripts(view: UIView, attr: JSON, target: Any) {
        if let scripts = attr["scripts"].array {
            for script in scripts {
                if let event = ScriptModel.EventType(rawValue: script["event"].stringValue), let type = ScriptModel.ScriptType(rawValue: script["type"].stringValue), let value = script["value"].string {
                    view.scripts[event] = ScriptModel(type: type, value: value)
                    switch event {
                    case .onclick:
                        if let button = view as? UIButton {
                            button.addTarget(target, action:  Selector(("onTap:")), for: .touchUpInside)
                        } else {
                            let gr = UITapGestureRecognizer(target: target, action: Selector(("onTap:")))
                            view.addGestureRecognizer(gr)
                            gr.delegate = target as? UIGestureRecognizerDelegate
                            ( view as? SJUIView)?.canTap = true
                        }
                        view.isUserInteractionEnabled = true
                    case .onlongtap:
                        let gr = UILongPressGestureRecognizer(target: target, action: Selector(("onLongTap:")))
                        view.addGestureRecognizer(gr)
                        gr.delegate = target as? UIGestureRecognizerDelegate
                        view.isUserInteractionEnabled = true
                        ( view as? SJUIView)?.canTap = true
                    case .pan:
                        let gr = UIPanGestureRecognizer(target: target, action: Selector(("pan:")))
                        view.addGestureRecognizer(gr)
                        gr.delegate = target as? UIGestureRecognizerDelegate
                        view.isUserInteractionEnabled = true
                    case .swipe:
                        for direction in [.left,.right,.up,.down] as [UISwipeGestureRecognizer.Direction] {
                            let gr = UISwipeGestureRecognizer(target: target, action: Selector(("swipe:")))
                            view.addGestureRecognizer(gr)
                            gr.delegate = target as? UIGestureRecognizerDelegate
                            gr.direction = direction
                        }
                        view.isUserInteractionEnabled = true
                    case .rotate:
                        let gr = UIRotationGestureRecognizer(target: target, action: Selector(("rotate:")))
                        view.addGestureRecognizer(gr)
                        gr.delegate = target as? UIGestureRecognizerDelegate
                        view.isUserInteractionEnabled = true
                    default:
                        break
                    }
                }
            }
        }
    }
    
    open class func clearLayoutCache() {
        #if DEBUG
        let fm = FileManager.default
        let paths = NSSearchPathForDirectoriesInDomains(FileManager.SearchPathDirectory.cachesDirectory, FileManager.SearchPathDomainMask.userDomainMask, true)
        let cachesDirPath = paths[0]
        let layoutFileDirPath = "\(cachesDirPath)/\(layoutsDirectoryName)"
        let styleFileDirPath = "\(cachesDirPath)/\(stylesDirectoryName)"
        
        do {
            if fm.fileExists(atPath: layoutFileDirPath) {
                Logger.debug("[SwiftJsonUI] Clearing layout cache at: \(layoutFileDirPath)")
                try fm.removeItem(atPath: layoutFileDirPath)
            }
            if fm.fileExists(atPath: styleFileDirPath) {
                Logger.debug("[SwiftJsonUI] Clearing style cache at: \(styleFileDirPath)")
                try fm.removeItem(atPath: styleFileDirPath)
            }
        } catch {
            Logger.debug("[SwiftJsonUI] Failed to clear cache: \(error)")
        }
        #endif
    }
    
    open class func copyResourcesToDocuments() {
        loadConfigurationIfNeeded()
        #if DEBUG
        let fm = FileManager.default
        let bundlePath = Bundle.main.bundlePath
        let paths = NSSearchPathForDirectoriesInDomains(FileManager.SearchPathDirectory.cachesDirectory, FileManager.SearchPathDomainMask.userDomainMask, true)
        let cachesDirPath = paths[0]
        let layoutFileDirPath = "\(cachesDirPath)/\(layoutsDirectoryName)"
        
        // Clear all existing cache first to ensure fresh copy
        clearLayoutCache()
        
        // Also clear the in-memory style cache
        cleanStyleCache()
        Logger.debug("[SwiftJsonUI] Cleared style cache")
        
        // Copy layout files
        do {
            if !fm.fileExists(atPath: layoutFileDirPath) {
                try fm.createDirectory(atPath: layoutFileDirPath, withIntermediateDirectories: false, attributes: nil)
            }
            
            // Try to get layout files from the layouts directory (including subdirectories)
            var layoutURLs: [URL] = []
            
            // First try to get the directory URL
            if let layoutsDirURL = Bundle.main.url(forResource: layoutsDirectoryName, withExtension: nil) {
                // Enumerate all files recursively
                if let enumerator = fm.enumerator(at: layoutsDirURL, includingPropertiesForKeys: nil) {
                    for case let fileURL as URL in enumerator {
                        if fileURL.pathExtension == "json" {
                            layoutURLs.append(fileURL)
                        }
                    }
                }
            }
            
            // Fallback to urls(forResourcesWithExtension:subdirectory:) if enumeration didn't work
            if layoutURLs.isEmpty, let urls = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: layoutsDirectoryName) {
                layoutURLs = urls
            }
            
            if !layoutURLs.isEmpty {
                Logger.debug("[SwiftJsonUI] Found \(layoutURLs.count) layout files in \(layoutsDirectoryName)")
                for url in layoutURLs {
                    // Preserve subdirectory structure in cache
                    let bundleURL = Bundle.main.bundleURL
                    let relativePath = url.path.replacingOccurrences(of: bundleURL.path + "/", with: "")
                        .replacingOccurrences(of: "\(layoutsDirectoryName)/", with: "")
                    
                    let toPath = "\(layoutFileDirPath)/\(relativePath)"
                    let toURL = URL(fileURLWithPath: toPath)
                    
                    // Create subdirectories if needed
                    let toDir = toURL.deletingLastPathComponent().path
                    if !fm.fileExists(atPath: toDir) {
                        try fm.createDirectory(atPath: toDir, withIntermediateDirectories: true, attributes: nil)
                    }
                    
                    if fm.fileExists(atPath: toPath) {
                        try fm.removeItem(atPath: toPath)
                    }
                    try fm.copyItem(at: url, to: toURL)
                }
            } else {
                // Fallback for Synchronized projects - copy all JSON files from bundle root
                Logger.debug("[SwiftJsonUI] No layout directory found, copying all JSON files from bundle root")
                let contents = try fm.contentsOfDirectory(atPath: bundlePath)
                for content in contents {
                    if content.hasSuffix(".json") {
                        let toPath = "\(layoutFileDirPath)/\(content)"
                        if fm.fileExists(atPath: toPath) {
                            try fm.removeItem(atPath: toPath)
                        }
                        try fm.copyItem(atPath: "\(bundlePath)/\(content)", toPath: toPath)
                    }
                }
            }
        } catch let error {
            Logger.debug("[SwiftJsonUI] Error copying layout files: \(error)")
        }
        // Copy style files
        let styleFileDirPath = "\(cachesDirPath)/\(stylesDirectoryName)"
        do {
            if !fm.fileExists(atPath: styleFileDirPath) {
                try fm.createDirectory(atPath: styleFileDirPath, withIntermediateDirectories: false, attributes: nil)
            }
            
            // Try to get style files from the styles directory (including subdirectories)
            var styleURLs: [URL] = []
            
            // First try to get the directory URL
            if let stylesDirURL = Bundle.main.url(forResource: stylesDirectoryName, withExtension: nil) {
                // Enumerate all files recursively
                if let enumerator = fm.enumerator(at: stylesDirURL, includingPropertiesForKeys: nil) {
                    for case let fileURL as URL in enumerator {
                        if fileURL.pathExtension == "json" {
                            styleURLs.append(fileURL)
                        }
                    }
                }
            }
            
            // Fallback to urls(forResourcesWithExtension:subdirectory:) if enumeration didn't work
            if styleURLs.isEmpty, let urls = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: stylesDirectoryName) {
                styleURLs = urls
            }
            
            if !styleURLs.isEmpty {
                Logger.debug("[SwiftJsonUI] Found \(styleURLs.count) style files in \(stylesDirectoryName)")
                for url in styleURLs {
                    // Preserve subdirectory structure in cache
                    let bundleURL = Bundle.main.bundleURL
                    let relativePath = url.path.replacingOccurrences(of: bundleURL.path + "/", with: "")
                        .replacingOccurrences(of: "\(stylesDirectoryName)/", with: "")
                    
                    let toPath = "\(styleFileDirPath)/\(relativePath)"
                    let toURL = URL(fileURLWithPath: toPath)
                    
                    // Create subdirectories if needed
                    let toDir = toURL.deletingLastPathComponent().path
                    if !fm.fileExists(atPath: toDir) {
                        try fm.createDirectory(atPath: toDir, withIntermediateDirectories: true, attributes: nil)
                    }
                    
                    if fm.fileExists(atPath: toPath) {
                        try fm.removeItem(atPath: toPath)
                    }
                    try fm.copyItem(at: url, to: toURL)
                }
            } else {
                // Fallback for Synchronized projects - copy all JSON files to style cache as well
                Logger.debug("[SwiftJsonUI] No style directory found, copying all JSON files to style cache")
                let contents = try fm.contentsOfDirectory(atPath: bundlePath)
                for content in contents {
                    if content.hasSuffix(".json") && content != "sjui.config.json" {
                        let toPath = "\(styleFileDirPath)/\(content)"
                        if fm.fileExists(atPath: toPath) {
                            try fm.removeItem(atPath: toPath)
                        }
                        try fm.copyItem(atPath: "\(bundlePath)/\(content)", toPath: toPath)
                    }
                }
            }
        } catch let error {
            Logger.debug("[SwiftJsonUI] Error copying style files: \(error)")
        }
        // Copy script files
        let scriptFileDirPath = "\(cachesDirPath)/\(scriptsDirectoryName)"
        do {
            if !fm.fileExists(atPath: scriptFileDirPath) {
                try fm.createDirectory(atPath: scriptFileDirPath, withIntermediateDirectories: false, attributes: nil)
            }
            
            var scriptURLs: [URL] = []
            
            // First try to get the directory URL
            if let scriptsDirURL = Bundle.main.url(forResource: scriptsDirectoryName, withExtension: nil) {
                // Enumerate all files recursively
                if let enumerator = fm.enumerator(at: scriptsDirURL, includingPropertiesForKeys: nil) {
                    for case let fileURL as URL in enumerator {
                        if fileURL.pathExtension == "js" {
                            scriptURLs.append(fileURL)
                        }
                    }
                }
            }
            
            // Fallback to urls(forResourcesWithExtension:subdirectory:) if enumeration didn't work
            if scriptURLs.isEmpty, let urls = Bundle.main.urls(forResourcesWithExtension: "js", subdirectory: scriptsDirectoryName) {
                scriptURLs = urls
            }
            
            if !scriptURLs.isEmpty {
                Logger.debug("[SwiftJsonUI] Found \(scriptURLs.count) script files in \(scriptsDirectoryName)")
                for url in scriptURLs {
                    // Preserve subdirectory structure in cache
                    let bundleURL = Bundle.main.bundleURL
                    let relativePath = url.path.replacingOccurrences(of: bundleURL.path + "/", with: "")
                        .replacingOccurrences(of: "\(scriptsDirectoryName)/", with: "")
                    
                    let toPath = "\(scriptFileDirPath)/\(relativePath)"
                    let toURL = URL(fileURLWithPath: toPath)
                    
                    // Create subdirectories if needed
                    let toDir = toURL.deletingLastPathComponent().path
                    if !fm.fileExists(atPath: toDir) {
                        try fm.createDirectory(atPath: toDir, withIntermediateDirectories: true, attributes: nil)
                    }
                    
                    if fm.fileExists(atPath: toPath) {
                        try fm.removeItem(atPath: toPath)
                    }
                    try fm.copyItem(at: url, to: toURL)
                }
            }
        } catch let error {
            Logger.debug("[SwiftJsonUI] Error copying script files: \(error)")
        }
        #endif
    }
    
    @MainActor
    open class func getViewFromJSON(attr: JSON, target: Any, views: inout [String: UIView]) -> UIView? {
        let view: UIView
        switch(attr["type"].stringValue) {
        case "View", "SafeAreaView":
            view = SJUIView.createFromJSON(attr: attr, target: target, views: &views)
        case "GradientView":
            view = GradientView.createFromJSON(attr: attr, target: target, views: &views)
        case "Blur":
            view = SJUIVisualEffectView.createFromJSON(attr: attr, target: target, views: &views)
        case "CircleView":
            view = SJUICircleView.createFromJSON(attr: attr, target: target, views: &views)
        case "Scroll", "ScrollView":
            view = SJUIScrollView.createFromJSON(attr: attr, target: target, views: &views)
        case "Table":
            view = SJUITableView.createFromJSON(attr: attr, target: target, views: &views)
        case "Collection":
            view = SJUICollectionView.createFromJSON(attr: attr, target: target, views: &views)
        case "Segment":
            view = SJUISegmentedControl.createFromJSON(attr: attr, target: target, views: &views)
        case "Label":
            view = SJUILabel.createFromJSON(attr: attr, target: target, views: &views)
        case "IconLabel":
            view = SJUILabelWithIcon.createFromJSON(attr: attr, target: target, views: &views)
            break
        case "Button":
            view = SJUIButton.createFromJSON(attr: attr, target: target, views: &views)
        case "Image":
            view = SJUIImageView.createFromJSON(attr: attr, target: target, views: &views)
        case "NetworkImage":
            view = NetworkImageView.createFromJSON(attr: attr, target: target, views: &views)
        case "CircleImage":
            view = CircleImageView.createFromJSON(attr: attr, target: target, views: &views)
        case "Web":
            let w = WKWebView()
            view = w
        case "TextField":
            view = SJUITextField.createFromJSON(attr: attr, target: target, views: &views)
            break
        case "TextView":
            view = SJUITextView.createFromJSON(attr: attr, target: target, views: &views)
            break
        case "Switch", "Toggle":
            view = SJUISwitch.createFromJSON(attr: attr, target: target, views: &views)
            break
        case "Radio":
            view = SJUIRadioButton.createFromJSON(attr: attr, target: target, views: &views)
            break
        case "CheckBox", "Check":  // CheckBox is primary, Check is alias
            view = SJUICheckBox.createFromJSON(attr: attr, target: target, views: &views)
            break
        case "Progress":
            let v = UIProgressView()
            if let tintColor = UIColor.findColorByJSON(attr: attr["tintColor"]) {
                v.tintColor = tintColor
            }
            view = v
        case "Slider":
            let v = UISlider()
            if let tintColor = UIColor.findColorByJSON(attr: attr["tintColor"]) {
                v.tintColor = tintColor
            }
            view = v
        case "SelectBox":
            view = SJUISelectBox.createFromJSON(attr: attr, target: target, views: &views)
        case "Indicator":
            let style: UIActivityIndicatorView.Style
            switch attr["indicatorStyle"].stringValue {
            case "medium":
                style = .medium
            case "large":
                style = .large
            default:
                style = .medium
            }
            let i = UIActivityIndicatorView(style: style)
            if let color = UIColor.findColorByJSON(attr: attr["color"]) {
                i.color  = color
            }
            if let hidesWhenStopped = attr["hidesWhenStopped"].bool {
                i.hidesWhenStopped  = hidesWhenStopped
            }
            view = i
        default:
            return nil
        }
        return view
    }
    
    open class func getLayoutFileDirPath() -> String {
        loadConfigurationIfNeeded()
        let paths = NSSearchPathForDirectoriesInDomains(FileManager.SearchPathDirectory.cachesDirectory, FileManager.SearchPathDomainMask.userDomainMask, true)
        let cachesDirPath = paths[0]
        let layoutPath = "\(cachesDirPath)/\(layoutsDirectoryName)"
        
        // Log the path for debugging
        Logger.debug("[SwiftJsonUI] Layout directory path: \(layoutPath)")
        
        return layoutPath
    }
    
    open class func getStyleFileDirPath() -> String {
        loadConfigurationIfNeeded()
        let paths = NSSearchPathForDirectoriesInDomains(FileManager.SearchPathDirectory.cachesDirectory, FileManager.SearchPathDomainMask.userDomainMask, true)
        let cachesDirPath = paths[0]
        return "\(cachesDirPath)/\(stylesDirectoryName)"
    }
    
    open class func getScriptFileDirPath() -> String {
        loadConfigurationIfNeeded()
        let paths = NSSearchPathForDirectoriesInDomains(FileManager.SearchPathDirectory.cachesDirectory, FileManager.SearchPathDomainMask.userDomainMask, true)
        let cachesDirPath = paths[0]
        return "\(cachesDirPath)/\(scriptsDirectoryName)"
    }
    
    public class func getViewJSON(path: String) -> JSON? {
        let url = getURL(path: path)
        do {
            let jsonString = try String(contentsOfFile: url, encoding: String.Encoding.utf8)
            let enc:String.Encoding = String.Encoding.utf8
            let json = try JSON(data: jsonString.data(using: enc)!)
            return json
        } catch let error {
            Logger.debug("JSON encoding error \(error)")
            return nil
        }
    }
    
    public class func findViewJSON(byId viewId: String, inJSON json: JSON) -> JSON? {
        if let vId = json["id"].string {
            if viewId == vId {
                return json
            }
        }
        // Support both 'child' and 'children' keys
        let children = json["child"].array ?? json["children"].array
        if let children = children {
            for child in children {
                if let json = findViewJSON(byId: viewId, inJSON: child) {
                    return json
                }
            }
        }
        return nil
    }
    
    public class func cleanStyleCache() {
        styleCache = [String:JSON]()
    }
    
    // Helper method to convert binding_id to camelCase.
    // NOT the codegen's rule, although this comment used to say "same logic
    // as Ruby": Foundation's `capitalized` title-cases each segment
    // ("verify_2FA_form" -> "verify2FaForm") where Ruby's `capitalize` lowers
    // the rest ("verify2faForm"), and `split` drops empty segments. UIKit mode
    // is outside ruling U8 (include-child-ids-are-spelled-differently-on-each-
    // platform), so the behaviour is kept as it is; the SwiftUI Dynamic
    // IncludeExpander is the one held to the codegen.
    private class func convertBindingIdToCamelCase(_ bindingId: String) -> String {
        let components = bindingId.split(separator: "_")
        return components.enumerated().map { index, component in
            index == 0 ? String(component) : component.capitalized
        }.joined()
    }
    
}

@MainActor
public protocol ViewHolder: AnyObject {
    var _views: [String:UIView]
    {
        get
        set
    }
}

// Extension to provide default implementation for getView
public extension ViewHolder {
    func getView<T>(_ id: String) -> T? {
        return _views[id] as? T
    }
}

