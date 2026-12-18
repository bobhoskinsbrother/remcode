import 'dart:io';

import 'package:analyzer/dart/analysis/features.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:glados/glados.dart';

class SourceFile {
  SourceFile(this.path) : unit = parseFile(path: File(path).absolute.path, featureSet: FeatureSet.latestLanguageVersion()).unit;

  final String path;
  final CompilationUnit unit;

  String get layer => path.split('/')[1];

  Iterable<String> get imports => unit.directives
      .whereType<NamespaceDirective>()
      .map((d) => d.uri.stringValue ?? '');
}

List<SourceFile> production() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .map((f) => SourceFile(f.path))
    .toList();

List<SourceFile> inLayer(String layer) => production().where((f) => f.layer == layer).toList();

const pureDartLibraries = {'dart:core', 'dart:async', 'dart:collection', 'dart:convert', 'dart:typed_data', 'dart:math'};

class ShapeFinder extends RecursiveAstVisitor<void> {
  final List<String> found = [];

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.isStatic) found.add('static method ${node.name.lexeme}');
    super.visitMethodDeclaration(node);
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    if (node.members.length > 4) found.add('switch statement with ${node.members.length} cases');
    super.visitSwitchStatement(node);
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    if (node.cases.length > 4) found.add('switch expression with ${node.cases.length} cases');
    super.visitSwitchExpression(node);
  }

  @override
  void visitIfStatement(IfStatement node) {
    if (node.parent is! IfStatement && ladderLength(node) > 2) found.add('if/else-if ladder of ${ladderLength(node)}');
    super.visitIfStatement(node);
  }

  int ladderLength(IfStatement node) {
    final next = node.elseStatement;
    return next is IfStatement ? 1 + ladderLength(next) : 1;
  }
}

List<String> commentsIn(SourceFile file) {
  final comments = <String>[];
  Token? token = file.unit.beginToken;
  while (token != null && token.type != TokenType.EOF) {
    Token? comment = token.precedingComments;
    while (comment != null) {
      comments.add(comment.lexeme);
      comment = comment.next;
    }
    token = token.next;
  }
  return comments;
}

void main() {
  test('the importer found production code in every layer', () {
    expect(inLayer('domain'), isNotEmpty);
    expect(inLayer('application'), isNotEmpty);
    expect(inLayer('adapter'), isNotEmpty);
  });

  test('the domain imports only pure Dart and the domain', () {
    for (final file in inLayer('domain')) {
      for (final uri in file.imports) {
        final allowed = pureDartLibraries.contains(uri) ||
            uri.startsWith('package:remcode/domain/') ||
            (!uri.contains(':') && !uri.startsWith('../'));
        expect(allowed, isTrue, reason: '${file.path} imports $uri');
      }
    }
  });

  test('the domain does not reach the outside world', () {
    for (final file in inLayer('domain')) {
      for (final uri in file.imports) {
        expect(uri, isNot(anyOf('dart:io', startsWith('package:flutter'), startsWith('package:material_ui'))),
            reason: file.path);
      }
    }
  });

  test('the application imports only pure Dart, the domain and the application', () {
    for (final file in inLayer('application')) {
      for (final uri in file.imports) {
        final allowed = pureDartLibraries.contains(uri) ||
            uri.startsWith('package:remcode/domain/') ||
            uri.startsWith('package:remcode/application/') ||
            (!uri.contains(':') && (!uri.startsWith('../') || uri.startsWith('../domain/')));
        expect(allowed, isTrue, reason: '${file.path} imports $uri');
      }
    }
  });

  test('the domain and the application never import an adapter', () {
    for (final file in [...inLayer('domain'), ...inLayer('application')]) {
      expect(file.imports.where((u) => u.contains('/adapter/')), isEmpty, reason: file.path);
    }
  });

  test('there are no top-level functions except main', () {
    for (final file in production()) {
      final functions = file.unit.declarations.whereType<FunctionDeclaration>().map((f) => f.name.lexeme);
      final allowed = file.path == 'lib/main.dart' ? {'main'} : <String>{};
      expect(functions.toSet().difference(allowed), isEmpty, reason: file.path);
    }
  });

  test('there are no static methods, no switch over four cases and no if/else-if ladders', () {
    for (final file in production()) {
      final finder = ShapeFinder();
      file.unit.accept(finder);
      expect(finder.found, isEmpty, reason: file.path);
    }
  });

  test('there are no comments in production code', () {
    for (final file in production()) {
      expect(commentsIn(file), isEmpty, reason: file.path);
    }
  });

  test('there are no comments in tests', () {
    final tests = Directory('test')
        .listSync(recursive: true)
        .whereType<File>()
        .followedBy(Directory('integration_test').existsSync()
            ? Directory('integration_test').listSync(recursive: true).whereType<File>()
            : const <File>[])
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => SourceFile(f.path));
    for (final file in tests) {
      expect(commentsIn(file), isEmpty, reason: file.path);
    }
  });
}
