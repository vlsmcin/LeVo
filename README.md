# LeVo

**LeVo** é um aplicativo mobile em Flutter para ajudar passageiros de transporte público a decidir **qual ônibus pegar**, combinando mapa interativo, previsão dinâmica de chegada (ETA), **nível de lotação colaborativo** e **alertas comunitários** sobre as condições da via e de cada veículo.

---

## Principais Funcionalidades

- **Mapa Interativo de Transporte (`OpenFreeMap`)**
  - Mapa vetorial limpo (sem necessidade de chave de API, com fallback automático) exibindo o traçado completo das linhas, paradas e posição da frota.
  - Ícones dinâmicos de ônibus que mudam de cor em tempo real conforme a lotação (**Leve**, **Moderado**, **Cheio** e **Intenso/Superlotado**).
  - Busca rápida por linhas e paradas, filtro de rota ativa e centralização por GPS do dispositivo com guardrails para a área atendida.

- **Dois Modos de Operação (Ao Vivo e Simulado)**
  - **Rio · Copacabana (`Ao vivo`)**: integração em tempo real com a API pública oficial de GPS da **SMTR Rio** (`its.mobilidade.rio`), monitorando as linhas **483** (*Penha ↔ General Osório*) e **456** (*Norte Shopping ↔ General Osório*) no corredor Botafogo / Copacabana / Ipanema.
  - **Recife · Porto Digital (`Simulado`)**: simulação contínua de frota em corredores viários reais próximos ao **Prédio NERD / Porto Digital**, cobrindo as linhas **107** (*TI Recife ↔ Cruz Cabugá*) e **032** (*Setúbal ↔ Derby*).

- **Hub da Linha e Recomendação Inteligente**
  - Recomendação automática de **qual próximo ônibus vale mais a pena embarcar** na parada selecionada (ou na parada mais próxima), equilibrando tempo de espera, lotação e alertas de problemas no veículo.
  - **Termômetro da Linha** com alternância de sentido (*Ida* / *Volta*), progresso dos veículos parada a parada, indicação de conexões com outras linhas e avisos ativos no trecho.

- **Lotação e Alertas Comunitários**
  - **Relato de Lotação por Veículo**: atualização rápida por faixa de ocupação ou número estimado de passageiros diretamente na prévia ou na tela de detalhes do ônibus.
  - **Alertas de Condição do Ônibus** (vinculados individualmente a cada veículo): *Ônibus quebrado*, *Ônibus sujo*, *Sem ar-condicionado*, *Muito lento / Atrasado* e *Outro aviso*.
  - **Alertas de Via no Mapa** (georreferenciados e com confirmação de outros passageiros): *Trânsito intenso*, *Acidente na via*, *Obra / Interdição*, *Buraco / Alagamento*, *Ônibus parado na via* e *Ponto sem luz / Risco*.

---

## Tecnologias e Pacotes

- **Flutter** (Material 3 · Dart SDK `^3.13.7`)
- [`flutter_map`](https://pub.dev/packages/flutter_map) & [`flutter_map_vector_tiles`](https://pub.dev/packages/flutter_map_vector_tiles) — renderização do mapa e tiles vetoriais do OpenFreeMap
- [`latlong2`](https://pub.dev/packages/latlong2) — cálculos geodésicos, indexação de polilinhas e projeção de paradas/rotas
- [`geolocator`](https://pub.dev/packages/geolocator) — localização atual do usuário
- [`http`](https://pub.dev/packages/http) — consumo da API de GPS da SMTR Rio e da Overpass API (OpenStreetMap)

---

## Estrutura do Projeto

```text
lib/
├── data/        # Repositórios de linhas/paradas e traçados viários (Recife e Rio/Copacabana)
├── models/      # Modelos de domínio (rotas, paradas, ocupação, ônibus e alertas comunitários)
├── screens/     # Mapa principal (MapHomeScreen), Hub da Linha e Detalhes do Ônibus
├── services/    # GPS ao vivo SMTR Rio, simulação, cálculo de ETA, recomendação e alertas
└── widgets/     # Termômetro da linha, marcadores dinâmicos, bottom sheets e barra de busca
test/            # Testes unitários e de widgets para serviços, cálculos e telas
```

> **Nota sobre dados na versão atual (`v0.1.0`)**: No modo **Rio · Copacabana**, as posições e velocidades dos veículos vêm ao vivo da API pública da SMTR Rio. Os relatos colaborativos de lotação e os alertas comunitários são mantidos em memória durante a sessão local do aplicativo.

---

## Como Executar

Pré-requisito: ter o [Flutter SDK](https://docs.flutter.dev/get-started/install) instalado e configurado.

```bash
# Instalar dependências
flutter pub get

# Executar o aplicativo em modo desenvolvimento
flutter run

# Executar a suíte de testes automatizados
flutter test

# Gerar o APK de release (Android)
flutter build apk --release
```
