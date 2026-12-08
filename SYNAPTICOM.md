# Synapticom Suporte

Versão modificada do [RustDesk](https://github.com/rustdesk/rustdesk) 1.5.4, distribuída sob a mesma
licença AGPL-3.0 (ver `LICENCE`). O código original é de Purslane Tech Pte. Ltd. e colaboradores.

## O que mudou em relação ao RustDesk 1.5.4

- `src/common.rs` (`aplicar_synapticom`): nome do programa, servidor e chave embutidos
  (vêm do build, pelas variáveis `SYN_SERVIDOR` e `SYN_CHAVE`), acesso só com o clique de
  quem está no computador, sem atualização automática para o RustDesk oficial, idioma
  português do Brasil e telas de servidor e segurança escondidas.
- Ícones e logo da Synapticom (`res/`, `flutter/assets/`, `flutter/windows/runner/resources/`).
- Nome e empresa nos dados do executável (`Cargo.toml`, `flutter/windows/runner/Runner.rc`).
- Cartão "Instalar" da tela inicial em branco com o azul da marca
  (`flutter/lib/desktop/pages/desktop_home_page.dart`).
- Compilação só para Windows x64 em `.github/workflows/synapticom.yml`.
