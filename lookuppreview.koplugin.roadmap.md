# Lookup Preview — Roadmap

O que falta implementar no [Lookup Preview](./lookuppreview.koplugin.md). Os itens já entregues (fases 0 a 3, itens D.1 a D.7 e o registro de cada versão até a v1.7.3) saíram deste arquivo e continuam no histórico do git.

**Legenda:** ⬜ pendente · 🟨 em andamento · ⏸️ adiado · ❌ descartado
**Valor:** ★ (baixo) a ★★★★★ (alto) · **Esforço:** Baixo / Médio / Alto

Versão atual: **v1.7.3**

## Próximas entregas

| Versão | Item | Valor | Esforço | Status |
|---|---|---|---|---|
| v1.8.0 | **4.1 Nota de estudo com contexto**: termo, definição e/ou tradução, frase e referência do livro, numa nota do KOReader presa ao trecho | ★★★ | Médio | ⬜ |
| v1.9.0 | **4.4 Preferências por livro** (idiomas e cards) em `doc_settings`, herdando as globais | ★★ | Médio | ⬜ |
| v1.10.0 | **4.2 Histórico de consultas**, com favoritos e opção de limpar | ★★★ | Médio–alto | ⬜ |
| v1.11.0 | **4.3 Cache persistente** para uso offline, com indicação de "salvo" e ação Atualizar (depende da 4.2) | ★★ | Médio | ⬜ |

Toda entrega sobe a versão em `_meta.lua`, no `.md` do plugin (badge e linha de versão) e no `README.md`, e passa no `luacheck` sem avisos.

A ordem segue o custo-benefício: 4.1 e 4.4 custam quase nada; a 4.3 depende da 4.2 para os favoritos e é o maior trabalho. A 4.1 se sobrepõe em parte ao botão do Vocabulary Builder, e a 4.3 e a 4.4 criam dados persistentes que depois precisam ser migrados.

---

## Custo-benefício

Estimativas, **não medições**, para um e-reader típico. Num e-reader, a bateria vai sobretudo para o Wi-Fi, depois para as atualizações da tela e-ink, e bem menos para CPU e gravações.

| Item | Desempenho | Armazenamento | Bateria | Benefício |
|---|---|---|---|---|
| **4.4** | Desprezível: lê valores que o KOReader já carregou; grava só quando uma opção muda | Alguns bytes por livro | Nenhum custo extra | Médio (alto para quem lê em vários idiomas) |
| **4.1** | Baixo, só quando usada: converter o HTML leva milissegundos; uma atualização de tela pequena | ~0,2–2 KB por nota | Desprezível (sem rede: usa o que está no card) | Alto para estudo |
| **4.2** | Baixo por consulta (com SQLite, quase nada; num arquivo regravado inteiro, dezenas de ms) | ~40–60 KB | Baixo | Alto |
| **4.3** | Médio (alto com o formato errado: um arquivo de ~1 MB lido ao abrir cada livro e regravado a cada resposta) | ~0,5–1,5 MB + favoritos | **Pode economizar**: cada resposta do cache é uma consulta a menos pelo Wi-Fi | Médio (alto para quem lê offline) |

**Recomendações:**

1. **SQLite na 4.2 e na 4.3**, no mesmo banco. O KOReader já traz `lua-ljsqlite3` (usado pelo Vocabulary Builder). Uma linha lida ou gravada por consulta, gravações atômicas e nada lido ao abrir o livro.
2. **Medir depois de implementar** com testes de contagem, no estilo dos `budgets` do Dictionary Explorer (arquivos, leituras, gravações, consultas; não tempo):
   - 4.1: nenhuma consulta na rede ao salvar a nota;
   - 4.4: nenhuma gravação por consulta;
   - 4.2: no máximo uma linha gravada por consulta;
   - 4.3: o cache nunca é lido inteiro ao abrir um livro; uma linha lida por consulta; nenhuma consulta na rede para uma resposta salva e válida.

---

## 4.1 — Nota de estudo

Um botão que cria um destaque no trecho selecionado e anexa a ele uma nota já preenchida com o que foi consultado. A referência do livro vem do próprio destaque, então a nota aparece nas anotações e sai na exportação do KOReader (Markdown, Joplin, Readwise…).

Hoje o botão Note (card Translate) guarda só a tradução, e o Vocabulary Builder guarda palavra e frase no próprio banco, fora das anotações. A nota de estudo junta as partes e fica no livro.

```text
casa (s. f.)
Edifício destinado a habitação; moradia.
— Dicionário Aberto

Tradução (pt → en): house
Frase: "O livro fica na casa da avó."
```

**Decisões (usuário, 2026-10-12):**

| # | Ponto | Decisão |
|---|---|---|
| 1 | Onde fica o botão | Nos cards Dictionary e Translate. No Translate, rever o botão Note atual: virar a nota de estudo ou ficar ao lado dela |
| 2 | O que entra na nota | Caixas de marcar nas configurações (Content → card → opções): definição do resultado mostrado, tradução, frase em volta da seleção |
| 3 | Definições longas | Texto puro, com limite de tamanho e marca de onde foi cortado |
| 4 | Revisão antes de salvar | Padrão: salvar direto, com confirmação junto ao card. Uma configuração troca para abrir o editor de nota do KOReader já preenchido |
| 5 | Consultas feitas dentro do carrossel | A nota fica presa ao trecho do livro e registra os dois: "Consultado: X (a partir de 'Y')" |

**A decidir:**

- Translate ou Wikipedia ainda não carregados (modo Manual, sem rede): proposta, a nota leva o que já está carregado e avisa o que ficou de fora, sem disparar consultas.
- O tamanho do limite de definição e o texto da marca de corte.
- Já existe um destaque sobre o mesmo trecho: acrescentar à nota existente ou criar outra.
- Testes: suíte nova cobrindo o conteúdo para cada combinação de caixas, o corte, os modos direto e com editor, e uma consulta aninhada.

## 4.4 — Preferências por livro

Algumas opções podem valer só para o livro aberto, guardadas nos metadados dele (`doc_settings`, pasta `.sdr`), como os dicionários preferidos por livro do KOReader. Um livro sem valor próprio segue a configuração geral.

**Precedência:** escolha na consulta (só o idioma de origem) → este livro → configuração geral.

**Decisões (usuário, 2026-10-12):**

| # | Ponto | Decisão |
|---|---|---|
| 1 | Opções por livro | Idioma da Wikipedia, idioma de origem da tradução e cards (visíveis, ordem, card de abertura). Idioma de destino opcional, a avaliar. Aparência, carregamento online e botões continuam só globais |
| 2 | Como definir | Dentro de cada opção: "Só para este livro" e, com valor próprio, "Seguir a configuração geral (…)". Sem submenu que repita as opções |
| 3 | Mudanças feitas pelo card | Vão para o livro se ele já tem valor próprio para a opção; senão, para a configuração geral |
| 4 | Idioma do próprio livro | "Idioma do livro" como escolha para a Wikipedia e a origem da tradução, pelos metadados (a maioria dos EPUB informa); sem o dado, segue a configuração geral |
| 5 | Indicação | Só no menu: "(este livro)" quando o valor vem do livro |
| 6 | Esquecer | "Esquecer as configurações deste livro" no submenu do livro |

```text
Wikipédia
  Idioma: Français (este livro)
    Seguir a configuração geral (English)
    Idioma do livro
    ● Français
    …
```

**A decidir:**

- Conciliar as decisões 2 e 6. Proposta, a confirmar com o usuário: um item pequeno **"Este livro"** no menu do plugin, só com o que o livro tem de próprio e a ação "Esquecer".
- Como "Só para este livro" aparece em listas (idiomas: um item no topo) e nas outras opções (cards).
- "Idioma do livro" e a opção do KOReader que já usa o idioma do livro na tradução. Proposta: a do plugin vale para o plugin; a do KOReader, para o tradutor nativo.
- Se o idioma de destino entra como opção por livro.
- Testes: suíte nova cobrindo a precedência, "Só para este livro" e "Seguir a configuração geral", mudança pelo card, "Idioma do livro" com e sem metadados, "(este livro)", "Esquecer" e dois livros com valores diferentes.

## 4.2 — Histórico de consultas

Uma lista persistente das consultas que abriram o carrossel, para reabrir uma consulta sem achar o trecho no livro, marcar favoritos e limpar o resto. Nada do que existe cobre isso: o histórico do KOReader é só do dicionário e reabre o popup nativo; o cache em memória é invisível; a pilha de consultas some ao fechar o carrossel; o Vocabulary Builder serve à revisão espaçada.

Cada item guarda texto, livro, data e cards vistos.

- **Tocar** reabre o carrossel com aquele texto: o dicionário responde sempre; Translate e Wikipedia vêm do cache, se ainda estiverem lá (offline com a 4.3).
- **Toque longo** marca ou desmarca o favorito, ou remove o item.
- **Limpar** apaga o histórico e mantém os favoritos.
- Uma consulta reaberta não tem seleção no livro: Highlight, Search, Note, Sentence e a nota de estudo ficam ocultos, como nas consultas aninhadas.

```text
Histórico de consultas            [Este livro | Todos]
★ casa              Dicionário · Tradução   O cortiço · 12/10/2026 14:32
  saudade           Dicionário              O cortiço · 12/10/2026 14:10
[Limpar histórico]
```

**Decisões (usuário, 2026-10-12):**

| # | Ponto | Decisão |
|---|---|---|
| 1 | Onde abrir a lista | Menu do plugin, ação de gesto do KOReader (Dispatcher, para usar num toque ou no Quick Dock) e um acesso dentro do carrossel |
| 2 | O que registrar | Só a consulta que abriu o carrossel; links, termos editados e toques longos dentro dele não entram |
| 3 | Privacidade | Opção própria para desligar o registro |
| 4 | Escopo | Filtrada pelo livro aberto, com a opção de ver todos |
| 5 | Relação com a 4.1 e o Vocabulary Builder | Lista simples, sem marcar o que virou nota ou foi para o Vocabulary Builder |
| 6 | Limite e formato | 200 itens (os mais antigos saem primeiro; favoritos nunca saem sozinhos), com a data completa |

**A decidir:**

- O acesso dentro do carrossel. Proposta: "Histórico" no fim da lista de cards aberta pelo título.
- Se a opção do KOReader que desliga o histórico do dicionário também desliga este. Proposta: sim.
- Onde gravar: arquivo próprio no diretório de configurações, no mesmo formato da 4.3 (**recomendado: SQLite**).
- Se o texto aparece como foi consultado ou já limpo.
- A data no formato do idioma do KOReader (`12/10/2026 14:32` em pt_BR).
- Testes: suíte nova cobrindo o registro (só a consulta raiz), o limite de 200 com favoritos, os filtros, reabrir sem seleção, favoritar, remover, limpar e desligar.

## 4.3 — Cache persistente (offline)

Gravar em disco as respostas de Translate e Wikipedia, que hoje ficam num cache em memória de 64 itens, perdido ao reiniciar. Uma consulta já feita continua disponível depois de reiniciar, mesmo sem rede. Não baixa nada antecipadamente, e o dicionário fica de fora por ser local. Acrescenta a indicação de que a resposta veio do disco, com a data, e a ação Atualizar; com a 4.2, permite reabrir itens antigos offline.

```text
Português → English ▾ · salvo em 12/10/2026
```

**Decisões (usuário, 2026-10-12):**

| # | Ponto | Decisão |
|---|---|---|
| 1 | Tamanho | 500 respostas; as menos usadas saem primeiro (LRU) |
| 2 | Validade | 30 dias para a Wikipedia; traduções não expiram. Vencida: consultada de novo com rede, mostrada com a data sem rede |
| 3 | Onde aparece o "salvo" | No subtítulo, com a data |
| 4 | Atualizar | Sempre que a resposta vem do disco; consulta de novo e substitui (como o Retry, com `retry.svg`) |
| 5 | Limpar | Opção própria nas configurações |
| 6 | Histórico e privacidade | Histórico desligado desliga também o cache em disco. As respostas dos favoritos da 4.2 ficam até serem apagadas manualmente, fora do limite e da validade |
| 7 | Gravação | A cada resposta nova, de forma atômica, para não corromper o arquivo se o aparelho desligar no meio |

**A decidir:**

- Confirmar que a validade de 30 dias vale só para a Wikipedia.
- Com o histórico desligado, o cache em memória continua (proposta: sim); e o que já está no disco é apagado ou só deixa de ser usado?
- Onde fica "Limpar cache" (perto de "Online card loading", em Content), se "Limpar histórico" oferece limpar o cache junto, e como se apagam as respostas dos favoritos.
- O formato (o mesmo da 4.2; **recomendado: SQLite**) e o da data no subtítulo.
- Testes: suíte nova cobrindo a persistência entre sessões, o limite de 500, a validade de 30 dias com e sem rede, "salvo em", Atualizar, limpar, histórico desligado, favoritos preservados e um arquivo corrompido não quebrando o plugin.
