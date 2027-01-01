import SceneKit

/// Entre un 3D y las cuentas de FiguraReglas: arma la malla de un OBJ y saca los puntos de una escena para saber si es un cuerpo
/// entero. No abre ni guarda archivos: eso solo lo hace EscaneoVista. Prueba, en la Mac: Pruebas/FiguraEscena.
enum FiguraEscena {
    /// La malla ya leída, como un nodo que se puede dibujar.
    static func nodo(_ m: FiguraMalla) -> SCNNode {
        SCNNode(geometry: SCNGeometry(sources: [fuente(m.puntos, .vertex), fuente(m.normales(), .normal)],
                                      elements: [SCNGeometryElement(indices: m.indices, primitiveType: .triangles)]))
    }
    /// La misma malla con un color por punto (la cara escaneada). SceneKit mezcla en luz lineal: los colores se pasan de sRGB.
    static func nodo(_ m: FiguraMalla, colores: [SIMD4<UInt8>]) -> SCNNode {
        let lineal = (0..<256).map { i -> Float in
            let c = Double(i) / 255
            return Float(c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4))
        }
        let c = colores.map { SIMD3<Float>(lineal[Int($0.x)], lineal[Int($0.y)], lineal[Int($0.z)]) }
        let g = SCNGeometry(sources: [fuente(m.puntos, .vertex), fuente(m.normales(), .normal), fuente(c, .color)], elements: [SCNGeometryElement(indices: m.indices, primitiveType: .triangles)])
        let piel = SCNMaterial()
        piel.lightingModel = .lambert
        piel.isDoubleSided = true
        g.materials = [piel]
        return SCNNode(geometry: g)
    }
    private static func fuente(_ v: [SIMD3<Float>], _ que: SCNGeometrySource.Semantic) -> SCNGeometrySource {
        SCNGeometrySource(data: v.withUnsafeBytes { Data($0) }, semantic: que, vectorCount: v.count, usesFloatComponents: true, componentsPerVector: 3,
                          bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<SIMD3<Float>>.stride)
    }

    static func triangulos(_ raiz: SCNNode) -> Int {
        var t = 0
        raiz.enumerateHierarchy { n, _ in t += n.geometry?.elements.reduce(0) { $0 + $1.primitiveCount } ?? 0 }
        return t
    }

    /// Los puntos de toda la escena, en su lugar. De una malla muy grande toma una muestra pareja. Vacío si no se dejan leer.
    static func puntos(_ raiz: SCNNode, muestra: Int = 200_000) -> [SIMD3<Float>] {
        var todos: [SIMD3<Float>] = [], cuantos = 0
        raiz.enumerateHierarchy { n, _ in cuantos += n.geometry?.sources(for: .vertex).first?.vectorCount ?? 0 }
        let paso = max(1, cuantos / max(1, muestra))
        raiz.enumerateHierarchy { n, _ in
            guard let s = n.geometry?.sources(for: .vertex).first, s.usesFloatComponents, s.bytesPerComponent == 4, s.componentsPerVector >= 3 else { return }
            let lugar = n.simdWorldTransform
            s.data.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
                for i in stride(from: 0, to: s.vectorCount, by: paso) {
                    let d = s.dataOffset + i * s.dataStride
                    guard d >= 0, d + 12 <= b.count else { break }
                    let x = b.loadUnaligned(fromByteOffset: d, as: Float.self), y = b.loadUnaligned(fromByteOffset: d + 4, as: Float.self), z = b.loadUnaligned(fromByteOffset: d + 8, as: Float.self)
                    let p = lugar * SIMD4<Float>(x, y, z, 1)
                    todos.append(SIMD3<Float>(p.x, p.y, p.z))
                }
            }
        }
        return todos
    }
}
