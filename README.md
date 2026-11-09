# Deslota

Aplicativo Flutter para ajudar a escolher qual ônibus pegar considerando a
lotação simulada e o horário de chegada ao destino. A tela atual é a adaptação
funcional do protótipo [`Protótipo_ qual ônibus pegar_.html`](Protótipo_%20qual%20ônibus%20pegar_.html).

## Funcionalidades

- Seleção entre seis linhas e seus trajetos.
- Definição de horário limite ou uso do modo “sem horário limite”.
- Recomendação baseada na lotação e na possibilidade de chegar antes do limite.
- Linha do tempo com a chegada de cada ônibus e do horário limite.
- Indicadores de lotação, horário de passagem e previsão de chegada.
- Envio de relato da quantidade de pessoas diretamente na página do ônibus,
  com confirmação visual.
- Atualização manual dos horários simulados.
- Abertura de uma página de detalhes ao tocar em um ônibus.
- Exibição de nome, número, passageiros e capacidade do ônibus selecionado.

## Dados mockados

Os dados ficam em [`lib/data/mock_bus_repository.dart`](lib/data/mock_bus_repository.dart).
O repositório expõe seis linhas, quatro próximas chegadas por linha, duração do
trajeto, lotação, nome e número do veículo, passageiros, capacidade, horário do último relato e quantidade de relatos. Os minutos
de chegada são relativos ao momento em que a tela foi atualizada; portanto, eles
não representam dados de transporte em tempo real.

Para conectar uma API, substitua `MockBusRepository` por uma implementação com
a mesma responsabilidade e mantenha os modelos em [`lib/models/bus_route.dart`](lib/models/bus_route.dart).
Os relatos atualmente apenas exibem um `SnackBar` e não são persistidos.

## Executar

```bash
flutter pub get
flutter run
```

O projeto usa Material 3 e não depende de pacotes externos.
