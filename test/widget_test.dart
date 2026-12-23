import 'package:flutter_test/flutter_test.dart';

import 'package:onde_esta_shared/models/item.dart';
import 'package:onde_esta_shared/models/space.dart';

void main() {
  test('Item.estadoLabel devolve etiquetas em pt-PT', () {
    expect(Item(id: '1', nome: 'Berbequim').estadoLabel, 'Guardado');
    expect(
      Item(id: '2', nome: 'Livro', estado: 'emprestado').estadoLabel,
      'Emprestado',
    );
    expect(
      Item(id: '3', nome: 'Chave', estado: 'desaparecido').estadoLabel,
      'Desaparecido',
    );
  });

  test('Space.toJson / fromJson preserva os campos', () {
    final s = Space(
      id: 's1',
      name: 'Cozinha',
      type: 'divisao',
      posX: 2,
      posY: 3,
      width: 4,
      height: 2.5,
    );
    final copy = Space.fromJson(s.toJson());
    expect(copy.id, 's1');
    expect(copy.name, 'Cozinha');
    expect(copy.isDivisao, isTrue);
    expect(copy.posX, 2);
    expect(copy.height, 2.5);
  });
}
