# Explicação do projeto, conceito a conceito

Este documento explica cada peça do `zstock_report.prog.abap` pensando em quem vem de Python. A ideia é tu conseguir replicar o relatório sozinho depois de ler.

## 1. O que é um "report" ABAP

No SAP, um **report** é um programa executável com tela de filtros e saída em lista/grade. É o formato mais antigo e ainda o mais comum de programa customizado dentro de empresa. Pensa num script Python com `argparse` que imprime uma tabela formatada, só que a tela e a grade são geradas pelo próprio SAP.

Todo objeto customizado no SAP começa com **Z** ou **Y** (namespace do cliente). Por isso o programa se chama `ZSTOCK_REPORT` e não `STOCK_REPORT`: sem o Z, tu estaria tentando criar objeto no namespace da SAP.

## 2. `TYPES` e tabela interna

```abap
TYPES: BEGIN OF ty_stock,
         matnr TYPE mara-matnr,
         ...
       END OF ty_stock,
       tt_stock TYPE STANDARD TABLE OF ty_stock WITH EMPTY KEY.
```

- `TYPES ... BEGIN OF ... END OF` define uma **estrutura**, equivalente a uma `dataclass` ou `TypedDict`.
- `TYPE mara-matnr` significa "o mesmo tipo do campo MATNR da tabela MARA". Em vez de declarar `CHAR(40)` na mão, tu herda o tipo do dicionário de dados. Se a SAP mudar o tamanho do campo, teu código acompanha.
- `tt_stock` é uma **tabela interna**: uma lista em memória de estruturas `ty_stock`. É o `list[Estoque]` do Python, com a diferença de que o ABAP tem vários tipos de tabela interna (standard, sorted, hashed), cada um com custo de busca diferente. `WITH EMPTY KEY` diz que não há chave definida, o padrão pra lista simples.

## 3. Tela de seleção

```abap
SELECT-OPTIONS: s_matnr FOR mara-matnr,
                s_werks FOR mard-werks.
PARAMETERS: p_min TYPE mard-labst DEFAULT 0.
```

- `PARAMETERS` é um campo simples, tipo um argumento `--min` do argparse.
- `SELECT-OPTIONS` é um campo de **faixa**: de/até, valores individuais, exclusões. Por baixo, ele vira uma tabela interna de condições (sign, option, low, high) que o `WHERE ... IN @s_matnr` consome direto. É um conceito sem equivalente direto em Python: o filtro já nasce no formato que o SQL entende.
- Como os campos referenciam campos do dicionário (`FOR mara-matnr`), o SAP gera automaticamente o **F4** (ajuda de busca com lista de valores) e a validação de tipo. Tu não escreve nada disso.
- `TEXT-001` é um **elemento de texto**: texto traduzível fora do código. Nada de string solta na tela, porque sistema SAP costuma rodar em vários idiomas.

## 4. As tabelas do SAP usadas

| Tabela | O que guarda | Paralelo |
|---|---|---|
| `MARA` | Dados gerais do material (código, unidade) | tabela `produtos` |
| `MAKT` | Descrição do material por idioma | tabela `produto_descricoes` |
| `MARD` | Estoque por centro e depósito | tabela `estoque` |

O SAP separa descrição em tabela própria porque cada material tem descrição em vários idiomas. O campo `SPRAS` é o idioma, e `sy-langu` é o idioma do login do usuário. `sy-` é o prefixo das **variáveis de sistema**: `sy-langu` (idioma), `sy-uname` (usuário), `sy-datum` (data), `sy-subrc` (código de retorno). Pensa no módulo `os`/`sys` do Python, só que global e sempre disponível.

## 5. Open SQL, o SELECT

```abap
SELECT mara~matnr, ...
  FROM mara
  INNER JOIN makt ON makt~matnr = mara~matnr AND makt~spras = @sy-langu
  INNER JOIN mard ON mard~matnr = mara~matnr
  WHERE mara~matnr IN @s_matnr
    AND mard~werks IN @s_werks
  GROUP BY ...
  HAVING SUM( mard~labst ) >= @p_min
  INTO CORRESPONDING FIELDS OF TABLE @rt_stock.
```

- **Open SQL** é o SQL do ABAP: tu escreve uma vez e o SAP traduz pro banco que estiver embaixo (HANA, Oracle etc.). A sintaxe moderna (7.40+) separa os campos por vírgula e marca variáveis ABAP com `@`, as **host variables**. Sem o `@`, o banco tentaria interpretar `s_matnr` como coluna.
- `mara~matnr` usa `~` onde o SQL comum usa ponto. É só sintaxe do Open SQL.
- A agregação (`SUM` + `GROUP BY` + `HAVING`) acontece **no banco**, não na aplicação. Regra de ouro do ABAP de performance: nunca trazer linha pra memória pra somar no loop se o banco pode somar. Em entrevista de academia, essa frase vale ouro.
- `INTO CORRESPONDING FIELDS OF TABLE` joga o resultado na tabela interna casando os campos **pelo nome**. Se a ordem das colunas mudar, nada quebra.

## 6. `sy-subrc` e `MESSAGE`

Depois de quase toda operação, o ABAP preenche `sy-subrc`: `0` deu certo, `4` é o clássico "não encontrou". É o código de retorno estilo C que o ABAP carrega até hoje, convivendo com exceções modernas.

`MESSAGE ... TYPE 'S' DISPLAY LIKE 'W'` mostra uma mensagem de sucesso (`S`) com cara de aviso (`W`, amarelo). Os tipos são `S` sucesso, `W` aviso, `E` erro, `I` informação. Mensagem tipo `E` interrompe o fluxo, parecido com levantar exceção.

## 7. Classe local e métodos estáticos

```abap
CLASS lcl_stock_report DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-METHODS: read_stock RETURNING VALUE(rt_stock) TYPE tt_stock,
                   display IMPORTING it_stock TYPE tt_stock.
ENDCLASS.
```

- `lcl_` é o prefixo de convenção pra **classe local** (definida dentro do programa). Classe global, criada na SE24/ADT e reutilizável, usa `ZCL_`.
- `CLASS-METHODS` é método estático, o `@staticmethod` do Python. Chama com `lcl_stock_report=>read_stock( )`, onde `=>` é o acesso estático e `->` é o acesso por instância.
- `IMPORTING`/`RETURNING` declaram a assinatura: o que entra e o que sai, sempre tipado. `VALUE(...)` indica passagem por valor; sem ele, o padrão em alguns casos é por referência.
- Separar `read_stock` de `display` é o mesmo princípio de separar leitura de apresentação em qualquer linguagem. Num projeto real, a leitura viraria uma classe global testável e o report só orquestraria.

## 8. ALV com `CL_SALV_TABLE`

ALV é a grade padrão do SAP: o usuário ordena, filtra, soma coluna, exporta pra Excel e salva layout, tudo sem tu programar. Existem três gerações (funções `REUSE_ALV_*`, `CL_GUI_ALV_GRID` e `CL_SALV_TABLE`); a última é a recomendada pra relatório simples.

```abap
cl_salv_table=>factory(
  IMPORTING r_salv_table = DATA(lo_alv)
  CHANGING  t_table      = it_stock ).
```

- `DATA(lo_alv)` declara a variável **inline**, inferindo o tipo do retorno. É o equivalente a não anotar o tipo em Python quando ele é óbvio, só que aqui o compilador sabe o tipo exato.
- Prefixos de convenção: `lo_` objeto local, `lt_` tabela local, `lx_` exceção, `ls_` estrutura, `lv_` variável simples. Não é regra da linguagem, é convenção que todo time SAP reconhece de relance.
- `abap_true` é a constante booleana. ABAP não tem tipo boolean de verdade; usa `ABAP_BOOL`, um char de 1 posição com `'X'` pra verdadeiro e espaço pra falso. Sim, é isso mesmo.
- O `TRY/CATCH cx_salv_msg` captura a exceção da fábrica do ALV. Exceções no ABAP moderno são classes que herdam de `CX_ROOT`, igual a hierarquia de exceções do Python.

## 9. `START-OF-SELECTION`, o main

```abap
START-OF-SELECTION.
  DATA(lt_stock) = lcl_stock_report=>read_stock( ).
  lcl_stock_report=>display( lt_stock ).
```

Report ABAP é orientado a **eventos**: `INITIALIZATION` (antes da tela), `AT SELECTION-SCREEN` (validação dos filtros), `START-OF-SELECTION` (o corpo principal, depois do F8), `END-OF-SELECTION`. Não há uma função `main`; o runtime chama os blocos na ordem dos eventos. Quem vem de script linear estranha no começo, mas é só um ciclo de vida fixo.

## Roteiro pra replicar sozinho

1. Cria o programa `ZSTOCK_REPORT` na SE38 ou no ADT.
2. Declara os tipos e a tabela interna.
3. Monta a tela de seleção com dois `SELECT-OPTIONS` e um `PARAMETERS`.
4. Escreve a classe local com `read_stock` e `display` vazios, só pra compilar.
5. Implementa o `SELECT` com JOIN e agregação.
6. Implementa o ALV com `CL_SALV_TABLE`.
7. Liga tudo no `START-OF-SELECTION` e testa com filtros vazios (traz tudo) e com um material específico.

Se travar em algum passo, o erro de sintaxe do ABAP costuma apontar a linha exata. Compila com Ctrl+F2 antes de executar, sempre.
