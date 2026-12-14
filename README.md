# ABAP Stock Report (ALV)

Relatório clássico em ABAP que lista o estoque livre de materiais por centro e depósito, com tela de seleção e saída em ALV orientado a objetos (`CL_SALV_TABLE`).

Projeto de estudo da trilha SAP ABAP, construído para dominar os fundamentos que aparecem em qualquer projeto real e em desafios técnicos de academias SAP.

## O que o relatório faz

1. O usuário filtra por material, centro e estoque mínimo na tela de seleção.
2. O programa lê `MARA` (material), `MAKT` (descrição) e `MARD` (estoque por depósito) com um único `SELECT` com `JOIN`, agregando o estoque com `SUM` + `GROUP BY` direto no banco.
3. O resultado é exibido em grade ALV com ordenação, filtro e exportação para Excel.

## Conceitos demonstrados

- Tela de seleção com `SELECT-OPTIONS` e `PARAMETERS`
- Open SQL moderno: `JOIN`, agregação, `HAVING`, host variables com `@`
- Tipos locais (`TYPES`) e tabelas internas tipadas
- Classe local orientada a objetos separando leitura e exibição
- ALV orientado a objetos com `CL_SALV_TABLE`
- Tratamento de exceção com `TRY/CATCH` e `sy-subrc`

## Estrutura

```
src/
  zstock_report.prog.abap   " programa principal (report)
EXPLICACAO.md               " explicação conceito a conceito, com paralelos em Python
```

## Como executar

Requer um sistema SAP com acesso de desenvolvimento (por exemplo, o trial do SAP ABAP Platform ou um ambiente de academia):

1. Crie o programa `ZSTOCK_REPORT` na transação `SE38` (ou no ADT/Eclipse).
2. Cole o conteúdo de `src/zstock_report.prog.abap`.
3. Crie o elemento de texto `001` com o título "Filtros".
4. Execute com `F8`, informe os filtros e veja a grade ALV.

> Honestidade de escopo: este é um projeto de estudo dos fundamentos do ABAP clássico. O código segue a sintaxe do ABAP 7.40+ e foi revisado estaticamente; ele não foi executado contra um sistema SAP produtivo.

## Próximos passos da trilha

- ABAP orientado a objetos completo (classes globais, interfaces, exceções)
- RAP e ABAP Cloud (CDS views, behavior definitions, serviços OData)
- Integração (BAPI, IDoc, APIs REST)
