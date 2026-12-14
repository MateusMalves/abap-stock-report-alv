*&---------------------------------------------------------------------*
*& Report ZSTOCK_REPORT
*&---------------------------------------------------------------------*
*& Relatório de estoque por centro/depósito com saída ALV.
*&
*& Demonstra os fundamentos do ABAP clássico moderno:
*&   - tela de seleção (SELECT-OPTIONS / PARAMETERS)
*&   - Open SQL com JOIN e agregação no banco (GROUP BY)
*&   - tabelas internas tipadas e expressões de construtor (VALUE)
*&   - classe local orientada a objetos separando leitura e exibição
*&   - ALV orientado a objetos (CL_SALV_TABLE) com layout e funções
*&---------------------------------------------------------------------*
REPORT zstock_report.

*----------------------------------------------------------------------*
* Tipos locais: a "estrutura" do relatório.
* Em ABAP, TYPES define um tipo reutilizável. A tabela interna
* tt_stock é o equivalente a uma list[dict] tipada em Python.
*----------------------------------------------------------------------*
TYPES: BEGIN OF ty_stock,
         matnr TYPE mara-matnr,   " código do material
         maktx TYPE makt-maktx,   " descrição do material
         werks TYPE mard-werks,   " centro (planta)
         lgort TYPE mard-lgort,   " depósito
         labst TYPE mard-labst,   " estoque livre
         meins TYPE mara-meins,   " unidade de medida
       END OF ty_stock,
       tt_stock TYPE STANDARD TABLE OF ty_stock WITH EMPTY KEY.

*----------------------------------------------------------------------*
* Tela de seleção: o SAP gera a tela automaticamente a partir daqui.
* SELECT-OPTIONS vira um campo com intervalo (de/até) e múltiplos
* valores; PARAMETERS é um campo simples. É o "argparse" do ABAP,
* só que visual e com ajuda de busca (F4) automática.
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE TEXT-001.
  SELECT-OPTIONS: s_matnr FOR mara-matnr,
                  s_werks FOR mard-werks.
  PARAMETERS: p_min TYPE mard-labst DEFAULT 0.
SELECTION-SCREEN END OF BLOCK b1.

*----------------------------------------------------------------------*
* Classe local: separa a leitura dos dados da exibição.
* Métodos estáticos (CLASS-METHODS) funcionam como @staticmethod.
*----------------------------------------------------------------------*
CLASS lcl_stock_report DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-METHODS:
      " Lê o estoque já agregado por material/centro/depósito.
      read_stock
        RETURNING VALUE(rt_stock) TYPE tt_stock,
      " Exibe a tabela interna em ALV.
      display
        IMPORTING it_stock TYPE tt_stock.
ENDCLASS.

CLASS lcl_stock_report IMPLEMENTATION.

  METHOD read_stock.
    " Open SQL: o ABAP traduz para o SQL do banco do SAP (HANA etc.).
    " Pontos importantes:
    "   - JOIN entre MARA (material), MAKT (descrição) e MARD (estoque)
    "   - WHERE usa as faixas da tela de seleção (IN @s_matnr)
    "   - SUM + GROUP BY agregam no banco, não na aplicação
    "   - HAVING filtra depois da agregação (estoque mínimo)
    "   - @ escapa variáveis ABAP dentro do SQL (host variables)
    SELECT mara~matnr,
           makt~maktx,
           mard~werks,
           mard~lgort,
           SUM( mard~labst ) AS labst,
           mara~meins
      FROM mara
      INNER JOIN makt
        ON makt~matnr = mara~matnr
       AND makt~spras = @sy-langu
      INNER JOIN mard
        ON mard~matnr = mara~matnr
      WHERE mara~matnr IN @s_matnr
        AND mard~werks IN @s_werks
      GROUP BY mara~matnr, makt~maktx, mard~werks, mard~lgort, mara~meins
      HAVING SUM( mard~labst ) >= @p_min
      ORDER BY mara~matnr, mard~werks, mard~lgort
      INTO CORRESPONDING FIELDS OF TABLE @rt_stock.

    " sy-subrc é o código de retorno clássico do ABAP:
    " 0 = encontrou linhas, 4 = nada encontrado.
    IF sy-subrc <> 0.
      MESSAGE 'Nenhum material encontrado para os critérios.' TYPE 'S'
        DISPLAY LIKE 'W'.
    ENDIF.
  ENDMETHOD.

  METHOD display.
    " CL_SALV_TABLE é o ALV orientado a objetos: grade com ordenação,
    " filtro, exportação para Excel e layout, quase sem código.
    TRY.
        cl_salv_table=>factory(
          IMPORTING r_salv_table = DATA(lo_alv)
          CHANGING  t_table      = it_stock ).

        " Liga a barra de funções padrão (ordenar, filtrar, exportar).
        lo_alv->get_functions( )->set_all( abap_true ).

        " Título da grade.
        lo_alv->get_display_settings( )->set_list_header(
          'Estoque por centro e depósito' ).

        " Ajusta a largura das colunas ao conteúdo.
        lo_alv->get_columns( )->set_optimize( abap_true ).

        lo_alv->display( ).

      CATCH cx_salv_msg INTO DATA(lx_error).
        MESSAGE lx_error->get_text( ) TYPE 'E'.
    ENDTRY.
  ENDMETHOD.

ENDCLASS.

*----------------------------------------------------------------------*
* START-OF-SELECTION é o "main" do relatório: dispara depois que o
* usuário preenche a tela de seleção e clica em Executar (F8).
*----------------------------------------------------------------------*
START-OF-SELECTION.
  DATA(lt_stock) = lcl_stock_report=>read_stock( ).
  lcl_stock_report=>display( lt_stock ).
