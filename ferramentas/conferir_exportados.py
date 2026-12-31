"""Abre os arquivos que o app salvou no celular com programas que não são nossos."""
import datetime
import sqlite3
import sys

import openpyxl

excel, sqlite = sys.argv[1:]
abas = openpyxl.load_workbook(excel)
assert abas.sheetnames == ["Lançamentos", "Transferências", "Contas", "Categorias"], abas.sheetnames
linhas = list(abas["Lançamentos"].values)
assert len(linhas) == 2001, len(linhas)
assert linhas[1] == (
    datetime.datetime(2026, 1, 1, 8), "Despesa", None, 'Pão & café <"1">', "Carteira", 1), linhas[1]
assert round(sum(l[5] for l in linhas[1:]) * 100) == sum(100 + i for i in range(2000))
assert list(abas["Contas"].values)[1] == ("Carteira", -123.45)

banco = sqlite3.connect(sqlite)
assert banco.execute("pragma integrity_check").fetchall() == [("ok",)]
assert banco.execute("select count(*), round(sum(valor) * 100), min(data) from lancamentos").fetchone() == (
    2000, sum(100 + i for i in range(2000)), "2026-01-01 08:00:00")
assert banco.execute("select * from transferencias").fetchall() == [
    (1, "2026-01-02 09:00:00", 50.0, "Carteira", "Banco")]
print("ok: os arquivos salvos abrem e têm todos os dados")
