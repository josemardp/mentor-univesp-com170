"""Ponto de entrada antigo. Não coleta nem envia credenciais ao GitHub."""


def main():
    print("Integracao antiga com o GitHub desativada. Nenhum dado enviado.")
    print("O guia usa as variaveis de ambiente AVA_USUARIO e AVA_SENHA no computador.")
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
