# -*- coding: utf-8 -*-
"""Gera o painel local. Com --render-only, reutiliza os dados sem acessar o AVA."""
import sys

import coletar
import render


def main():
    if "--render-only" in sys.argv:
        return render.main()

    codigo = coletar.main()
    # O HTML deve mostrar a ressalva mesmo quando a coleta falhou. Renderizar
    # o último retrato não transforma a leitura parcial ou expirada em sucesso.
    saida = render.main()
    if saida:
        return saida
    if codigo:
        print("Leitura com ressalva. Confira o estado e a data no painel local.")
    return codigo


if __name__ == "__main__":
    sys.exit(main())
