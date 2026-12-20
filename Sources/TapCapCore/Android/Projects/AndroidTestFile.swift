//
//  AndroidTestFile.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import SwiftTreeSitter
import TreeSitterJava
import TreeSitterKotlin

/// A Kotlin or Java file, read with Tree-sitter: the classes in it and their tests. Nothing is built.
///
/// Tree-sitter turns code into a tree of nodes, and each language names its nodes its own way. Those
/// names are only used here.
struct AndroidTestFile {
    private let source: NSString
    private let root: Node?

    /// The file's package with a "." after it, or "" if it has none.
    private var package: String {
        let header = self.children(of: self.root).first { node in
            return ["package_header", "package_declaration"].contains(node.nodeType)
        }
        let name = self.child(of: header, types: ["identifier", "scoped_identifier"])

        return name.map { node in
            return "\(self.text(of: node))."
        } ?? ""
    }

    /// - Parameter isKotlin: Kotlin, or else Java.
    init(source: String, isKotlin: Bool) {
        let parser = Parser()
        try? parser.setLanguage(Language(isKotlin ? tree_sitter_kotlin() : tree_sitter_java()))
        self.source = source as NSString
        self.root = parser.parse(source)?.rootNode
    }

    /// Reads a file, or nil if it isn't Kotlin or Java.
    init?(url: URL) {
        guard ["kt", "java"].contains(url.pathExtension), let source = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }

        self.init(source: source, isKotlin: url.pathExtension == "kt")
    }

    /// The classes in the file, outer ones before the ones inside them.
    func classes() -> [AndroidTestClass] {
        return self.classes(in: self.root, outer: self.package)
    }

    /// - Parameter outer: what goes before the classes' names: the package, or the class they're in.
    private func classes(in node: Node?, outer: String) -> [AndroidTestClass] {
        return self.children(of: node).flatMap { child in
            guard let found = self.testClass(node: child, outer: outer) else {
                return self.classes(in: child, outer: outer)
            }

            return [found] + self.classes(in: child, outer: "\(found.id)$")
        }
    }

    private func testClass(node: Node, outer: String) -> AndroidTestClass? {
        let types = ["class_declaration", "object_declaration", "interface_declaration"]

        guard types.contains(node.nodeType ?? ""), let name = self.child(of: node, types: ["type_identifier", "identifier"]) else {
            return nil
        }

        let keywords = self.children(of: node) + self.children(of: self.modifiers(of: node))
        let isAbstract = keywords.contains { keyword in
            return ["abstract", "interface"].contains(self.text(of: keyword))
        }

        return AndroidTestClass(id: outer + self.text(of: name), name: self.text(of: name), isAbstract: isAbstract,
                                hasRunner: self.annotations(of: node).contains("RunWith"), parent: self.parent(of: node),
                                tests: self.tests(in: node))
    }

    /// The functions marked `@Test` that are a class's own, not in a class inside it.
    private func tests(in node: Node) -> [String] {
        return self.children(of: node).flatMap { child -> [String] in
            switch child.nodeType {
            case "class_declaration", "object_declaration", "interface_declaration":
                return []

            case "function_declaration", "method_declaration":
                guard self.annotations(of: child).contains("Test"),
                      let name = self.child(of: child, types: ["simple_identifier", "identifier"]) else {
                    return []
                }

                // Kotlin names can be in backquotes, which aren't part of them.
                return [self.text(of: name).trimmingCharacters(in: CharacterSet(charactersIn: "`"))]

            default:
                return self.tests(in: child)
            }
        }
    }

    /// The class a class inherits from. Kotlin lists it among the interfaces, but it's the one that's
    /// called: "Clickable, BaseTest()".
    private func parent(of node: Node) -> String? {
        for child in self.children(of: node) {
            if child.nodeType == "superclass" {
                return self.typeName(in: child)
            }

            if child.nodeType == "delegation_specifier", let call = self.child(of: child, types: ["constructor_invocation"]) {
                return self.typeName(in: call)
            }
        }

        return nil
    }

    /// The names of what's marked on a class or function, without their packages: "Test", "RunWith".
    private func annotations(of node: Node) -> [String] {
        return self.children(of: self.modifiers(of: node)).filter { child in
            return ["annotation", "marker_annotation"].contains(child.nodeType)
        }.compactMap { annotation in
            return self.typeName(in: annotation)
        }
    }

    // MARK: - Nodes
    /// The first type or name in a node, without its package or type parameters: "org.junit.Test" is "Test".
    private func typeName(in node: Node) -> String? {
        for child in self.children(of: node) {
            switch child.nodeType {
            case "type_identifier", "identifier":
                return self.text(of: child)

            case "scoped_identifier", "scoped_type_identifier", "user_type":
                return self.text(of: child).prefix { character in
                    return character != "<"
                }.split(separator: ".").last.map(String.init)

            case "constructor_invocation", "generic_type":
                return self.typeName(in: child)

            default:
                continue
            }
        }

        return nil
    }

    private func modifiers(of node: Node) -> Node? {
        return self.child(of: node, types: ["modifiers"])
    }

    private func child(of node: Node?, types: [String]) -> Node? {
        return self.children(of: node).first { child in
            return types.contains(child.nodeType ?? "")
        }
    }

    private func children(of node: Node?) -> [Node] {
        guard let node else {
            return []
        }

        return (0..<node.childCount).compactMap { index in
            return node.child(at: index)
        }
    }

    private func text(of node: Node) -> String {
        return self.source.substring(with: node.range)
    }
}
