import PhotosUI
import SceneKit
import SwiftUI
import UIKit

// MARK: - SceneKit Coordinator & Procedural Warm-Minimalist 140m² Builder

final class HomeTwinSceneController: NSObject {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    weak var scnView: SCNView?

    private var selectedNode: SCNNode?
    private var selectedOriginalEmissions: [SCNMaterial: Any] = [:]
    private var wallNodes: [SCNNode] = []
    private var ceilingNode: SCNNode?

    // House real-world footprint in meters: 14.0m (X) × 10.0m (Z)
    private let houseWidth: Float = 14.0
    private let houseDepth: Float = 10.0
    private let wallHeight: Float = 2.65

    // First-person camera state
    private var fpPosition = SCNVector3(0.4, 1.62, 1.8) // living/dining center
    private var fpYaw: Float = 0.0
    private var fpPitch: Float = -0.06
    private(set) var currentMode: Home3DViewMode = .aerial

    var onSelectAsset: ((String) -> Void)?
    var onSelectRoom: ((String) -> Void)?
    var onClearSelection: (() -> Void)?

    override init() {
        super.init()
        setupCameraAndLights()
    }

    private func setupCameraAndLights() {
        let camera = SCNCamera()
        camera.fieldOfView = 52
        camera.zNear = 0.1
        camera.zFar = 80
        camera.wantsHDR = false
        cameraNode.camera = camera
        cameraNode.name = "main-camera"
        scene.rootNode.addChildNode(cameraNode)

        // Soft warm ambient light
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.color = UIColor(red: 0.96, green: 0.94, blue: 0.90, alpha: 1.0)
        ambient.light?.intensity = 560
        scene.rootNode.addChildNode(ambient)

        // Warm sun directional key light
        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.color = UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1.0)
        sun.light?.intensity = 680
        sun.light?.castsShadow = true
        sun.light?.shadowRadius = 4
        sun.light?.shadowColor = UIColor.black.withAlphaComponent(0.24)
        sun.eulerAngles = SCNVector3(-Float.pi / 3.1, Float.pi / 5.0, 0)
        scene.rootNode.addChildNode(sun)

        // Soft cool fill light from opposite side
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .directional
        fill.light?.color = UIColor(red: 0.88, green: 0.92, blue: 0.98, alpha: 1.0)
        fill.light?.intensity = 220
        fill.eulerAngles = SCNVector3(-Float.pi / 4.0, -Float.pi * 0.72, 0)
        scene.rootNode.addChildNode(fill)
    }

    func rebuild(with archive: HomeTwinArchive, isDark: Bool, isPreview: Bool) {
        // Remove previous architecture nodes
        scene.rootNode.childNodes
            .filter { $0.name == "house-root" }
            .forEach { $0.removeFromParentNode() }
        wallNodes.removeAll()
        ceilingNode = nil

        scene.background.contents = isDark
            ? UIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1.0)
            : UIColor(red: 0.94, green: 0.93, blue: 0.91, alpha: 1.0)

        let houseRoot = SCNNode()
        houseRoot.name = "house-root"

        // Base architectural plinth slab
        let slabGeo = SCNBox(width: CGFloat(houseWidth + 0.6), height: 0.24, length: CGFloat(houseDepth + 0.6), chamferRadius: 0.06)
        slabGeo.firstMaterial?.diffuse.contents = isDark
            ? UIColor(red: 0.14, green: 0.14, blue: 0.15, alpha: 1.0)
            : UIColor(red: 0.84, green: 0.82, blue: 0.78, alpha: 1.0)
        let slabNode = SCNNode(geometry: slabGeo)
        slabNode.position = SCNVector3(0, -0.14, 0)
        houseRoot.addChildNode(slabNode)

        // Build each room's floor & low cutaway walls (or architectural walls)
        for room in archive.rooms {
            let roomNode = buildRoomNode(room, isPreview: isPreview)
            houseRoot.addChildNode(roomNode)
        }

        // Build each placed furniture / appliance / fixture asset
        for asset in archive.assets {
            guard let placement = asset.placement else { continue }
            let assetNode = buildAssetNode(asset, placement: placement)
            houseRoot.addChildNode(assetNode)
        }

        // Subtle warm ceiling plane shown ONLY during first-person indoor roam
        if !isPreview {
            let ceilGeo = SCNBox(width: CGFloat(houseWidth - 0.6), height: 0.06, length: CGFloat(houseDepth - 0.6), chamferRadius: 0)
            let ceilMat = SCNMaterial()
            ceilMat.diffuse.contents = uiColor(hex: "#F2EFE9")
            ceilGeo.firstMaterial = ceilMat
            let ceil = SCNNode(geometry: ceilGeo)
            ceil.position = SCNVector3(0, 2.72, 0)
            ceil.isHidden = currentMode != .firstPerson
            houseRoot.addChildNode(ceil)
            ceilingNode = ceil
        }

        scene.rootNode.addChildNode(houseRoot)

        if isPreview {
            setAerialCamera(animated: false, previewZoom: true)
            let spin = SCNAction.repeatForever(SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 54))
            houseRoot.runAction(spin)
        } else if currentMode == .aerial {
            setAerialCamera(animated: false, previewZoom: false)
        }
    }

    private func worldPoint(normX: Double, normY: Double) -> (x: Float, z: Float) {
        let wx = Float(normX - 0.5) * houseWidth
        let wz = Float(normY - 0.5) * houseDepth
        return (wx, wz)
    }

    private func buildRoomNode(_ room: HomeRoom, isPreview: Bool) -> SCNNode {
        let node = SCNNode()
        node.name = "room::\(room.id)"

        let r = room.floorRect
        let w = CGFloat(r.width) * CGFloat(houseWidth)
        let d = CGFloat(r.height) * CGFloat(houseDepth)
        let center = worldPoint(normX: r.centerX, normY: r.centerY)

        // Floor surface (continuous light beige-grey in public/utility, warm light wood in bedrooms)
        let floorGeo = SCNBox(width: max(0.2, w - 0.04), height: 0.04, length: max(0.2, d - 0.04), chamferRadius: 0.005)
        let floorMat = SCNMaterial()
        switch room.zone {
        case .social:
            floorMat.diffuse.contents = uiColor(hex: "#C3B7A6")
        case .privateSpace:
            floorMat.diffuse.contents = uiColor(hex: "#C7AE94")
        case .utility:
            floorMat.diffuse.contents = uiColor(hex: "#BEB4A6")
        }
        floorMat.roughness.contents = 0.72
        floorGeo.firstMaterial = floorMat
        let floorNode = SCNNode(geometry: floorGeo)
        floorNode.position = SCNVector3(center.x, 0.0, center.z)
        floorNode.name = "room::\(room.id)"
        node.addChildNode(floorNode)

        // Architectural walls — cutaway height in aerial/preview, full 2.7m in first-person
        let wallH: CGFloat = isPreview ? 1.25 : 1.75
        let wallGroup = SCNNode()
        wallGroup.name = "room-walls"
        let thickness: CGFloat = 0.11
        let wallMat = SCNMaterial()
        wallMat.diffuse.contents = uiColor(hex: "#E9E4DA")
        wallMat.roughness.contents = 0.85

        let windowMat = SCNMaterial()
        windowMat.diffuse.contents = UIColor(red: 0.72, green: 0.84, blue: 0.92, alpha: 0.42)
        windowMat.transparency = 0.48
        windowMat.roughness.contents = 0.12

        let halfW = Float(w) / 2
        let halfD = Float(d) / 2

        // Build 4 perimeter wall segments, leaving subtle openings for windows/doors
        let edges: [(WallEdge, SCNVector3, CGFloat, CGFloat)] = [
            (.top, SCNVector3(center.x, Float(wallH / 2), center.z - halfD), w, thickness),
            (.bottom, SCNVector3(center.x, Float(wallH / 2), center.z + halfD), w, thickness),
            (.left, SCNVector3(center.x - halfW, Float(wallH / 2), center.z), thickness, d),
            (.right, SCNVector3(center.x + halfW, Float(wallH / 2), center.z), thickness, d)
        ]

        for (edge, pos, segW, segD) in edges {
            // Skip open partition between living and dining for open-plan hall feel
            if (room.id == "living" && edge == .top) || (room.id == "dining" && edge == .bottom) {
                continue
            }
            if (room.id == "entryway" && edge == .left) || (room.id == "living" && edge == .right) {
                continue
            }

            let hasWindow = room.openings.contains { $0.edge == edge && $0.isWindow }
            let hasDoor = room.openings.contains { $0.edge == edge && !$0.isWindow }

            if hasWindow {
                // Low sill + translucent glazed window band
                let sillH: CGFloat = 0.42
                let sillGeo = SCNBox(width: segW, height: sillH, length: segD, chamferRadius: 0.01)
                sillGeo.firstMaterial = wallMat
                let sill = SCNNode(geometry: sillGeo)
                sill.position = SCNVector3(pos.x, Float(sillH / 2), pos.z)
                wallGroup.addChildNode(sill)

                let glassH = max(0.3, wallH - sillH - 0.15)
                let glassGeo = SCNBox(width: segW * 0.96, height: glassH, length: max(0.03, segD * 0.4), chamferRadius: 0)
                glassGeo.firstMaterial = windowMat
                let glass = SCNNode(geometry: glassGeo)
                glass.position = SCNVector3(pos.x, Float(sillH + glassH / 2), pos.z)
                wallGroup.addChildNode(glass)
            } else if hasDoor {
                // Split wall with charcoal door frame accent
                let frameGeo = SCNBox(width: segW * 0.98, height: wallH * 0.92, length: segD * 0.85, chamferRadius: 0.01)
                frameGeo.firstMaterial = wallMat
                let wallNode = SCNNode(geometry: frameGeo)
                wallNode.position = pos
                wallGroup.addChildNode(wallNode)

                let lintelGeo = SCNBox(
                    width: edge == .top || edge == .bottom ? min(segW * 0.36, 0.95) : thickness + 0.03,
                    height: min(wallH * 0.86, 1.5),
                    length: edge == .left || edge == .right ? min(segD * 0.36, 0.95) : thickness + 0.03,
                    chamferRadius: 0.01
                )
                let doorMat = SCNMaterial()
                doorMat.diffuse.contents = uiColor(hex: "#292929")
                lintelGeo.firstMaterial = doorMat
                let doorAccent = SCNNode(geometry: lintelGeo)
                doorAccent.position = SCNVector3(pos.x, Float(min(wallH * 0.86, 1.5) / 2), pos.z)
                wallGroup.addChildNode(doorAccent)
            } else {
                let wallGeo = SCNBox(width: segW, height: wallH, length: segD, chamferRadius: 0.01)
                wallGeo.firstMaterial = wallMat
                let wallNode = SCNNode(geometry: wallGeo)
                wallNode.position = pos
                wallGroup.addChildNode(wallNode)
            }
        }

        node.addChildNode(wallGroup)
        if !isPreview { wallNodes.append(wallGroup) }
        return node
    }

    private func buildAssetNode(_ asset: HomeAsset, placement: AssetPlacement) -> SCNNode {
        let container = SCNNode()
        container.name = "asset::\(asset.id)"

        let center = worldPoint(normX: placement.x, normY: placement.y)
        let w = CGFloat(max(0.28, placement.width * Double(houseWidth)))
        let d = CGFloat(max(0.24, placement.depth * Double(houseDepth)))
        let h = CGFloat(min(2.05, max(0.25, placement.heightMeters)))

        let baseColor = uiColor(hex: placement.hexColor)
        let mainMat = SCNMaterial()
        mainMat.diffuse.contents = baseColor
        mainMat.roughness.contents = 0.65

        let woodMat = SCNMaterial()
        woodMat.diffuse.contents = uiColor(hex: "#A98770")
        woodMat.roughness.contents = 0.6

        let darkMat = SCNMaterial()
        darkMat.diffuse.contents = uiColor(hex: "#292929")
        darkMat.roughness.contents = 0.4

        switch placement.meshKind {
        case .diningTable, .coffeeTable, .desk:
            // Rounded tabletop + slender architectural legs
            let topH: CGFloat = 0.07
            let topGeo = SCNBox(width: w, height: topH, length: d, chamferRadius: 0.035)
            topGeo.firstMaterial = mainMat
            let top = SCNNode(geometry: topGeo)
            top.position = SCNVector3(0, Float(h - topH / 2), 0)
            top.name = "asset::\(asset.id)"
            container.addChildNode(top)

            let legH = h - topH
            let legOffsets: [(Float, Float)] = [
                (-Float(w) * 0.38, -Float(d) * 0.34),
                ( Float(w) * 0.38, -Float(d) * 0.34),
                (-Float(w) * 0.38,  Float(d) * 0.34),
                ( Float(w) * 0.38,  Float(d) * 0.34)
            ]
            for (lx, lz) in legOffsets {
                let legGeo = SCNCylinder(radius: 0.03, height: legH)
                legGeo.firstMaterial = woodMat
                let leg = SCNNode(geometry: legGeo)
                leg.position = SCNVector3(lx, Float(legH / 2), lz)
                leg.name = "asset::\(asset.id)"
                container.addChildNode(leg)
            }

        case .sofa:
            // Rounded low-profile warm-minimalist sofa (base + backrest + armrests)
            let seatH = h * 0.48
            let seatGeo = SCNBox(width: w, height: seatH, length: d, chamferRadius: 0.08)
            seatGeo.firstMaterial = mainMat
            let seat = SCNNode(geometry: seatGeo)
            seat.position = SCNVector3(0, Float(seatH / 2), 0)
            seat.name = "asset::\(asset.id)"
            container.addChildNode(seat)

            let backH = h * 0.54
            let backGeo = SCNBox(width: w, height: backH, length: d * 0.26, chamferRadius: 0.07)
            backGeo.firstMaterial = mainMat
            let back = SCNNode(geometry: backGeo)
            back.position = SCNVector3(0, Float(seatH + backH * 0.35), -Float(d) * 0.36)
            back.name = "asset::\(asset.id)"
            container.addChildNode(back)

        case .bed:
            // Platform mattress + headboard + twin pillows
            let baseH = h * 0.56
            let mattressGeo = SCNBox(width: w, height: baseH, length: d, chamferRadius: 0.06)
            mattressGeo.firstMaterial = mainMat
            let mattress = SCNNode(geometry: mattressGeo)
            mattress.position = SCNVector3(0, Float(baseH / 2), 0)
            mattress.name = "asset::\(asset.id)"
            container.addChildNode(mattress)

            let headH = h * 1.45
            let headGeo = SCNBox(width: w + 0.08, height: headH, length: 0.12, chamferRadius: 0.03)
            headGeo.firstMaterial = woodMat
            let head = SCNNode(geometry: headGeo)
            head.position = SCNVector3(0, Float(headH / 2), -Float(d) * 0.48)
            head.name = "asset::\(asset.id)"
            container.addChildNode(head)

            let pillowMat = SCNMaterial()
            pillowMat.diffuse.contents = uiColor(hex: "#F5F2EC")
            for px in [-Float(w) * 0.22, Float(w) * 0.22] {
                let pGeo = SCNBox(width: w * 0.34, height: 0.14, length: 0.32, chamferRadius: 0.05)
                pGeo.firstMaterial = pillowMat
                let pillow = SCNNode(geometry: pGeo)
                pillow.position = SCNVector3(px, Float(baseH + 0.07), -Float(d) * 0.30)
                pillow.name = "asset::\(asset.id)"
                container.addChildNode(pillow)
            }

        case .tvConsole:
            let consoleGeo = SCNBox(width: w, height: h, length: d, chamferRadius: 0.03)
            consoleGeo.firstMaterial = mainMat
            let console = SCNNode(geometry: consoleGeo)
            console.position = SCNVector3(0, Float(h / 2), 0)
            console.name = "asset::\(asset.id)"
            container.addChildNode(console)

            // Slim dark screen above console
            let tvGeo = SCNBox(width: w * 0.56, height: 0.72, length: 0.04, chamferRadius: 0.01)
            tvGeo.firstMaterial = darkMat
            let tv = SCNNode(geometry: tvGeo)
            tv.position = SCNVector3(0, Float(h + 0.56), Float(d) * 0.15)
            tv.name = "asset::\(asset.id)"
            container.addChildNode(tv)

        case .fridge, .washer:
            let bodyGeo = SCNBox(width: w, height: h, length: d, chamferRadius: 0.03)
            bodyGeo.firstMaterial = darkMat
            let body = SCNNode(geometry: bodyGeo)
            body.position = SCNVector3(0, Float(h / 2), 0)
            body.name = "asset::\(asset.id)"
            container.addChildNode(body)

        case .diningChair:
            // Pair of minimal chairs along the dining table
            for offset in [-Float(w) * 0.32, 0, Float(w) * 0.32] {
                let cGeo = SCNBox(width: 0.42, height: 0.45, length: 0.40, chamferRadius: 0.05)
                cGeo.firstMaterial = woodMat
                let chair = SCNNode(geometry: cGeo)
                chair.position = SCNVector3(offset, 0.225, 0)
                chair.name = "asset::\(asset.id)"
                container.addChildNode(chair)
            }

        default:
            // Integrated cabinetry / wardrobe / general block
            let cabH = min(h, 1.68)
            let boxGeo = SCNBox(width: w, height: cabH, length: d, chamferRadius: 0.025)
            boxGeo.firstMaterial = mainMat
            let box = SCNNode(geometry: boxGeo)
            box.position = SCNVector3(0, Float(cabH / 2), 0)
            box.name = "asset::\(asset.id)"
            container.addChildNode(box)
        }

        container.position = SCNVector3(center.x, Float(placement.elevationMeters) + 0.02, center.z)
        container.eulerAngles.y = Float(placement.rotationDegrees * .pi / 180)
        return container
    }

    // MARK: - Camera Modes & Roaming Controls

    func setMode(_ mode: Home3DViewMode, focusRoom: HomeRoom?) {
        currentMode = mode
        let indoorScale: Float = mode == .firstPerson ? 1.55 : 1.0
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.35
        for wallGroup in wallNodes {
            wallGroup.scale = SCNVector3(1, indoorScale, 1)
        }
        ceilingNode?.isHidden = mode != .firstPerson
        SCNTransaction.commit()

        switch mode {
        case .aerial:
            scnView?.allowsCameraControl = true
            setAerialCamera(animated: true, previewZoom: false)
        case .firstPerson:
            scnView?.allowsCameraControl = false
            if let room = focusRoom {
                let pt = worldPoint(normX: room.floorRect.centerX, normY: room.floorRect.centerY)
                fpPosition = SCNVector3(pt.x, 1.48, pt.z)
            }
            fpPitch = -0.05
            applyFirstPersonTransform(animated: true)
        case .roomFocus:
            scnView?.allowsCameraControl = true
            if let room = focusRoom {
                focus(on: room)
            }
        }
    }

    func setAerialCamera(animated: Bool, previewZoom: Bool) {
        let targetPos = previewZoom
            ? SCNVector3(0, 12.8, 12.2)
            : SCNVector3(0, 14.2, 11.4)
        let action = {
            self.cameraNode.position = targetPos
            self.cameraNode.look(at: SCNVector3(0, 0.3, 0.3))
        }
        if animated {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.55
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            action()
            SCNTransaction.commit()
        } else {
            action()
        }
    }

    func focus(on room: HomeRoom) {
        let pt = worldPoint(normX: room.floorRect.centerX, normY: room.floorRect.centerY)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.55
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        if currentMode == .firstPerson {
            fpPosition = SCNVector3(pt.x, 1.55, pt.z)
            cameraNode.position = fpPosition
            cameraNode.eulerAngles = SCNVector3(fpPitch, fpYaw, 0)
        } else {
            cameraNode.position = SCNVector3(pt.x + 1.8, 5.2, pt.z + 3.8)
            cameraNode.look(at: SCNVector3(pt.x, 0.5, pt.z))
        }
        SCNTransaction.commit()
    }

    func rotateFirstPerson(deltaX: CGFloat, deltaY: CGFloat) {
        guard currentMode == .firstPerson else { return }
        fpYaw -= Float(deltaX) * 0.0065
        fpPitch = max(-0.55, min(0.45, fpPitch - Float(deltaY) * 0.005))
        cameraNode.eulerAngles = SCNVector3(fpPitch, fpYaw, 0)
    }

    func walkFirstPerson(forward: Float, strafe: Float) {
        guard currentMode == .firstPerson else { return }
        let step: Float = 0.55
        let dx = (-sin(fpYaw) * forward + cos(fpYaw) * strafe) * step
        let dz = (-cos(fpYaw) * forward - sin(fpYaw) * strafe) * step
        let nextX = max(-houseWidth * 0.45, min(houseWidth * 0.45, fpPosition.x + dx))
        let nextZ = max(-houseDepth * 0.45, min(houseDepth * 0.45, fpPosition.z + dz))
        fpPosition = SCNVector3(nextX, 1.55, nextZ)
        applyFirstPersonTransform(animated: true, duration: 0.22)
    }

    private func applyFirstPersonTransform(animated: Bool, duration: CFTimeInterval = 0.45) {
        if animated {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = duration
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
            cameraNode.position = fpPosition
            cameraNode.eulerAngles = SCNVector3(fpPitch, fpYaw, 0)
            SCNTransaction.commit()
        } else {
            cameraNode.position = fpPosition
            cameraNode.eulerAngles = SCNVector3(fpPitch, fpYaw, 0)
        }
    }

    // MARK: - Selection & Hit Testing

    @objc func handleTap(_ gesture: UITapGestureRecognizer) {
        guard let view = scnView else { return }
        let pt = gesture.location(in: view)
        let hits = view.hitTest(pt, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])

        for hit in hits {
            if let assetID = findPrefixedID(prefix: "asset::", from: hit.node) {
                highlight(node: findRootNode(prefix: "asset::", from: hit.node))
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onSelectAsset?(assetID)
                return
            }
        }
        for hit in hits {
            if let roomID = findPrefixedID(prefix: "room::", from: hit.node) {
                clearHighlight()
                onSelectRoom?(roomID)
                return
            }
        }
        clearHighlight()
        onClearSelection?()
    }

    @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard currentMode == .firstPerson, let view = scnView else { return }
        let translation = gesture.translation(in: view)
        rotateFirstPerson(deltaX: translation.x, deltaY: translation.y)
        gesture.setTranslation(.zero, in: view)
    }

    private func findPrefixedID(prefix: String, from node: SCNNode) -> String? {
        var current: SCNNode? = node
        while let n = current {
            if let name = n.name, name.hasPrefix(prefix) {
                return String(name.dropFirst(prefix.count))
            }
            current = n.parent
        }
        return nil
    }

    private func findRootNode(prefix: String, from node: SCNNode) -> SCNNode? {
        var current: SCNNode? = node
        var match: SCNNode?
        while let n = current {
            if let name = n.name, name.hasPrefix(prefix) {
                match = n
            }
            current = n.parent
        }
        return match
    }

    func clearHighlight() {
        for (material, original) in selectedOriginalEmissions {
            material.emission.contents = original
        }
        selectedOriginalEmissions.removeAll()
        selectedNode = nil
    }

    private func highlight(node: SCNNode?) {
        clearHighlight()
        guard let node else { return }
        selectedNode = node
        let glow = UIColor(red: 0.92, green: 0.36, blue: 0.08, alpha: 0.38)
        node.enumerateChildNodes { child, _ in
            for material in child.geometry?.materials ?? [] {
                if selectedOriginalEmissions[material] == nil {
                    selectedOriginalEmissions[material] = material.emission.contents ?? UIColor.black
                }
                material.emission.contents = glow
            }
        }
    }

    private func uiColor(hex: String) -> UIColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        if cleaned.count == 6 {
            let r = CGFloat((int >> 16) & 0xFF) / 255
            let g = CGFloat((int >> 8) & 0xFF) / 255
            let b = CGFloat(int & 0xFF) / 255
            return UIColor(red: r, green: g, blue: b, alpha: 1.0)
        }
        return UIColor(red: 0.85, green: 0.82, blue: 0.77, alpha: 1.0)
    }
}

// MARK: - SwiftUI Bridge for SceneKit

struct HomeTwinSCNView: UIViewRepresentable {
    @Environment(\.colorScheme) private var colorScheme
    let controller: HomeTwinSceneController
    let archive: HomeTwinArchive
    let isPreview: Bool
    let mode: Home3DViewMode

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = controller.scene
        view.pointOfView = controller.cameraNode
        view.antialiasingMode = .multisampling2X
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = !isPreview && mode != .firstPerson
        view.isUserInteractionEnabled = !isPreview
        controller.scnView = view

        if !isPreview {
            let tap = UITapGestureRecognizer(target: controller, action: #selector(HomeTwinSceneController.handleTap(_:)))
            view.addGestureRecognizer(tap)
            let pan = UIPanGestureRecognizer(target: controller, action: #selector(HomeTwinSceneController.handlePan(_:)))
            pan.maximumNumberOfTouches = 1
            view.addGestureRecognizer(pan)
        }

        controller.rebuild(with: archive, isDark: colorScheme == .dark, isPreview: isPreview)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        uiView.allowsCameraControl = !isPreview && mode != .firstPerson
        let darkNow = colorScheme == .dark
        uiView.scene?.background.contents = darkNow
            ? UIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1.0)
            : UIColor(red: 0.94, green: 0.93, blue: 0.91, alpha: 1.0)
    }
}

// MARK: - Space Tab 3D Preview Card

struct Home3DPreviewCard: View {
    let store: HomeTwinStore
    let onEnterRoam: () -> Void
    @State private var previewController = HomeTwinSceneController()

    var body: some View {
        TactileCard(padding: 16, spacing: 12, ambientGlow: MetaSelfStyle.amber, isElevated: true) {
            TactileSectionHeader(title: "三维住宅", symbol: "cube.transparent", tint: MetaSelfStyle.amber) {
                Text("鸟瞰 · 漫游")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            ZStack(alignment: .bottomLeading) {
                HomeTwinSCNView(
                    controller: previewController,
                    archive: store.archive,
                    isPreview: true,
                    mode: .aerial
                )
                .frame(height: 196)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.55)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .allowsHitTesting(false)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("沉浸式空间模型")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text("点击家具查档案 · 支持第一人称漫游")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.82))
                    }
                    Spacer()
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onEnterRoam()
                    } label: {
                        Label("进入漫游", systemImage: "figure.walk")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.11))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home-3d-enter-roam")
                }
                .padding(12)
            }
        }
    }
}

// MARK: - Full-Screen Interactive 3D Roam View

struct Home3DRoamFullScreenView: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeTwinStore
    let onOpenAssetDetail: (String) -> Void
    let onOpenRoomDetail: (String) -> Void

    @State private var controller = HomeTwinSceneController()
    @State private var mode: Home3DViewMode = .aerial
    @State private var activeRoomID: String = "living"
    @State private var tappedAssetID: String? = nil
    @State private var showingRealPhotos = false
    @State private var photoPickerItem: PhotosPickerItem?

    private var activeRoom: HomeRoom? {
        store.room(id: activeRoomID) ?? store.archive.rooms.first
    }

    private var tappedAsset: HomeAsset? {
        store.asset(id: tappedAssetID)
    }

    var body: some View {
        ZStack {
            HomeTwinSCNView(
                controller: controller,
                archive: store.archive,
                isPreview: false,
                mode: mode
            )
            .ignoresSafeArea()

            // Clean minimalist HUD — ZERO permanent labels over furniture
            VStack(spacing: 10) {
                topBar
                roomJumpStrip
                Spacer()

                if let asset = tappedAsset {
                    selectedAssetPopup(asset)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if mode == .firstPerson {
                    firstPersonWalkPad
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .onAppear {
            controller.onSelectAsset = { id in
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    tappedAssetID = id
                    if let asset = store.asset(id: id) {
                        activeRoomID = asset.roomID
                    }
                }
            }
            controller.onSelectRoom = { roomID in
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    tappedAssetID = nil
                    activeRoomID = roomID
                }
            }
            controller.onClearSelection = {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    tappedAssetID = nil
                }
            }
        }
        .sheet(isPresented: $showingRealPhotos) {
            realPhotoComparisonSheet
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .frame(width: 38, height: 38)
                    .background(MetaSelfStyle.surfaceElevated.opacity(0.92), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("退出三维漫游")
            .accessibilityIdentifier("home-3d-close")

            Spacer()

            HStack(spacing: 3) {
                ForEach(Home3DViewMode.allCases) { item in
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.84)) {
                            mode = item
                            controller.setMode(item, focusRoom: activeRoom)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 11, weight: .semibold))
                            Text(shortModeTitle(item))
                                .font(.caption.weight(mode == item ? .semibold : .medium))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(mode == item ? MetaSelfStyle.onAccent : MetaSelfStyle.ink)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(
                            mode == item ? MetaSelfStyle.accent : Color.clear,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                    .accessibilityIdentifier("home-3d-mode-\(item.rawValue)")
                }
            }
            .padding(4)
            .background(MetaSelfStyle.surfaceElevated.opacity(0.92), in: Capsule())

            Spacer()

            Button {
                showingRealPhotos = true
            } label: {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .frame(width: 38, height: 38)
                    .background(MetaSelfStyle.surfaceElevated.opacity(0.92), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("对照真实照片")
            .accessibilityIdentifier("home-3d-compare-photos")
        }
    }

    private func shortModeTitle(_ mode: Home3DViewMode) -> String {
        switch mode {
        case .aerial: "鸟瞰"
        case .firstPerson: "漫游"
        case .roomFocus: "房间"
        }
    }

    private var roomJumpStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(store.archive.rooms) { room in
                    let isActive = activeRoomID == room.id
                    Button {
                        activeRoomID = room.id
                        tappedAssetID = nil
                        controller.clearHighlight()
                        if mode == .aerial {
                            mode = .roomFocus
                        }
                        controller.setMode(mode, focusRoom: room)
                    } label: {
                        Text(room.name)
                            .font(.caption.weight(isActive ? .semibold : .medium))
                            .foregroundStyle(isActive ? MetaSelfStyle.onAccent : MetaSelfStyle.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                isActive ? MetaSelfStyle.coral : MetaSelfStyle.surfaceElevated.opacity(0.88),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home-3d-room-\(room.id)")
                }
            }
        }
    }

    private func selectedAssetPopup(_ asset: HomeAsset) -> some View {
        let roomName = store.room(id: asset.roomID)?.name ?? "住宅"
        return TactileCard(padding: 14, spacing: 8, ambientGlow: asset.category.tint, isElevated: true) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(asset.name)
                            .font(.headline)
                        Text(asset.category.title)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(asset.category.tint)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(asset.category.tint.opacity(0.14), in: Capsule())
                    }
                    Text("\(roomName) · \(asset.dimensions)")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                Spacer()
                Button {
                    withAnimation {
                        tappedAssetID = nil
                        controller.clearHighlight()
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                .buttonStyle(.plain)
            }

            if !asset.experience.isEmpty {
                Text(asset.experience)
                    .font(.footnote)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                Button {
                    let id = asset.id
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        onOpenAssetDetail(id)
                    }
                } label: {
                    Text("查看完整资产档案")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(MetaSelfStyle.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home-3d-open-asset-detail")
            }
        }
    }

    private var firstPersonWalkPad: some View {
        HStack {
            VStack(spacing: 6) {
                walkButton(symbol: "chevron.up", label: "前进") {
                    controller.walkFirstPerson(forward: 1, strafe: 0)
                }
                HStack(spacing: 6) {
                    walkButton(symbol: "chevron.left", label: "左移") {
                        controller.walkFirstPerson(forward: 0, strafe: -1)
                    }
                    walkButton(symbol: "chevron.down", label: "后退") {
                        controller.walkFirstPerson(forward: -1, strafe: 0)
                    }
                    walkButton(symbol: "chevron.right", label: "右移") {
                        controller.walkFirstPerson(forward: 0, strafe: 1)
                    }
                }
            }
            Spacer()
            Text("拖动画面环顾视角")
                .font(.caption)
                .foregroundStyle(MetaSelfStyle.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(MetaSelfStyle.surfaceElevated.opacity(0.88), in: Capsule())
        }
    }

    private func walkButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(MetaSelfStyle.ink)
                .frame(width: 40, height: 40)
                .background(MetaSelfStyle.surfaceElevated.opacity(0.92), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var realPhotoComparisonSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let room = activeRoom {
                        let photos = store.roomPhotoFilenames(for: room)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(room.name) · 实景对照")
                                    .font(.headline)
                                Text(room.purpose)
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }
                            Spacer()
                            Button("房间档案") {
                                showingRealPhotos = false
                                let id = room.id
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    onOpenRoomDetail(id)
                                }
                            }
                            .font(.footnote.weight(.medium))
                        }

                        if photos.isEmpty {
                            TactileCard(padding: 16, spacing: 10) {
                                Text("当前房间尚未导入真实照片")
                                    .font(.subheadline.weight(.medium))
                                Text("离线也可随时从相册添加实拍照片，便于与三维模型逐项对照。")
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                PhotosPicker(selection: $photoPickerItem, matching: .images) {
                                    Label("添加\(room.name)照片", systemImage: "photo.badge.plus")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(MetaSelfStyle.onAccent)
                                        .frame(maxWidth: .infinity, minHeight: 40)
                                        .background(MetaSelfStyle.accent, in: Capsule())
                                }
                            }
                        } else {
                            ForEach(photos, id: \.self) { file in
                                if let image = store.loadImage(named: file) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFit()
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                }
                            }
                            PhotosPicker(selection: $photoPickerItem, matching: .images) {
                                Label("继续添加实景照片", systemImage: "photo.badge.plus")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(MetaSelfStyle.ink)
                                    .frame(maxWidth: .infinity, minHeight: 42)
                                    .tactileRecessed(radius: 14)
                            }
                        }
                    }
                }
                .padding(HomeStyle.gutter)
            }
            .metaselfSurface()
            .navigationTitle("对照真实影像")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { showingRealPhotos = false }
                }
            }
            .onChange(of: photoPickerItem) { _, item in
                guard let item, let roomID = activeRoom?.id else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        store.addPhoto(toRoom: roomID, data: data)
                    }
                    photoPickerItem = nil
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
