# zisla para macOS

As tarefas de imagem, PDF e áudio mostram animações por operação: cadeado que fecha na criptografia, carimbo para marca d’água, conteúdo que se contrai na compressão e ondas que mudam na edição de áudio. As contagens continuam visíveis. Reduzir movimento mantém a ilustração parada. Execute `ZISLA_DEBUG_MOTION=processing make update` na raiz do repositório para abrir Ajustes com Ferramentas de imagem selecionada. Cada página de operação mostra sua animação de processamento. Alterne entre as ferramentas de imagem, PDF e áudio na barra lateral para ver as 49 animações. Esse modo não processa arquivos. Execute `make update` sem a variável para restaurar o funcionamento normal.

**Português (Brasil)** | [Idiomas da documentação](../../README.md)

Este diretório contém a implementação do zisla para macOS. Mova o ponteiro para o centro superior da tela para expandir a ilha; afaste-o para ocultá-la. A aplicação usa AppKit `NSPanel`, SwiftUI e serviços orientados a eventos, sem manter uma janela transparente permanente na área de ativação nem um ciclo de quadros enquanto está oculta.

Estes recursos refletem o código-fonte atual, incluindo implementações ainda não lançadas. Consulte as notas da versão instalada para verificar a disponibilidade.

Os targets Swift, o identificador do pacote, o diretório de dados locais e `zislactl` usam o identificador zisla. As atualizações migram automaticamente os dados locais e as preferências das versões anteriores.

O macOS 14 e versões posteriores são compatíveis. O macOS 26 usa Liquid Glass; o macOS 14/15 usa o material nativo do sistema como alternativa.

Ao abrir os ajustes, uma barra de rolagem fina aparece se o conteúdo da barra lateral ultrapassar a área visível. Ela fica oculta quando todo o conteúdo cabe nessa área. Escolha Sair na parte inferior da barra lateral dos Ajustes. As estatísticas de digitação e as atividades do resumo diário pendentes são salvas antes de fechar. Se não for possível salvar, o app permanece aberto para você tentar novamente.

## Recursos

### 12 módulos da ilha

Quando outro app usa o microfone enquanto ele está silenciado, a ilha mostra brevemente esse estado.

Na mesma linha do Qoder, marque “Internacional” e “China” separadamente. O título, o campo de entrada e as ações de cada credencial de site ficam na mesma linha. Durante a rolagem, as linhas expandidas diminuem um pouco na borda superior e aumentam na inferior. “Reduzir Movimento” desativa esse efeito.

| Módulo | Recursos implementados |
| --- | --- |
| Início | Resume sob demanda o temporizador Pomodoro atual, a primeira tarefa de IA ativa, os downloads nativos e o progresso de vários downloads de navegadores. |
| Sons e estatísticas do teclado | Oferece 20 sons de teclado integrados e controles independentes para estatísticas locais de digitação, tendências, linha do tempo por aplicação e mapa de calor por tecla. |
| Transferência | Arraste arquivos, mídia ou links para a área de ativação superior para mantê-los na bandeja de transferência, mostrá-los no Finder ou abrir o menu de compartilhamento do sistema. As capturas guardadas têm cartões azuis com largura dupla e uma categoria própria, com cópia de imagem, exportação PNG e exclusão. Comprima os arquivos e pastas selecionados em ZIP, redimensione ou converta as imagens selecionadas nas Ferramentas de imagem e devolva os resultados bem-sucedidos à bandeja, ou importe as imagens, os vídeos e os áudios selecionados para a biblioteca de mídia do estúdio preservando o projeto e a linha do tempo atuais. A ocultação inteligente procura localmente o texto sensível selecionado e o cobre com desfoque ou mosaico. Ajuste a intensidade; o desfoque começa no nível médio. O mosaico substitui a área coberta por blocos sintéticos opacos, sem amostrar os pixels originais. |
| Área de transferência | Guarda um histórico local pesquisável, filtra por imagem, URL e arquivo e permite marcar favoritos; o histórico e Ações rápidas (incluindo a detecção local de links) têm controles independentes. As novas imagens do histórico entram na fila de reconhecimento de texto no dispositivo; pesquise seu texto para encontrar a imagem original ou clique com o botão direito em uma imagem para reconhecer ou copiar seu texto. O reconhecimento em andamento pode ser cancelado; o reconhecimento em segundo plano não copia o texto automaticamente. |
| Monitoramento de IA | Agrega tarefas ativas, estados, tendências de tokens, mapas de calor de contribuições e avisos laterais de CLIs, aplicações de desktop e IDEs compatíveis. |
| Downloads | Usa `yt-dlp` para vídeo e áudio; sem `ffmpeg`, AVFoundation encapsula as faixas compatíveis e oferece uma alternativa de somente leitura para Bilibili. Os downloads mostram o progresso em porcentagem e uma animação de ondas ao concluir. |
| Agenda | Mostra o clima da localização atual e de até seis locais salvos; permite visualizar, criar e excluir eventos de calendário e lembretes e marcar lembretes como concluídos. O horário de atualização da lista do tempo aparece no cabeçalho, à esquerda do botão de atualizar. Quando faltam dados meteorológicos, outras fontes complementam o resultado mais completo; os dados disponíveis são mantidos se o restante não puder ser obtido. |
| E-mail | Lê as contas selecionadas do Mail.app para visualizar caixas de entrada, marcar mensagens como lidas, responder, redigir e mover mensagens para a lixeira. A caixa de entrada é atualizada em segundo plano a cada 5 minutos. A marcação em lote se aplica às mensagens já exibidas na lista atual. A lista de e-mails rola apenas na vertical; remetentes, assuntos e prévias longos são truncados no fim da linha. Quando a lista pode rolar, a barra de rolagem permanece visível sem alterar a largura das linhas. Se a mensagem selecionada ainda estiver na lista, ela volta a ser exibida ao reabrir a ilha. |
| Notas | Usa Notas da Apple como única fonte de dados para visualizar, editar, criar e excluir notas Markdown, com prévia ao vivo e gravação automática das alterações. |
| Mixer de volume de aplicações | No macOS 14.4+, permite ajustar o volume e silenciar cada aplicação em reprodução, lembrando seu volume; exige a permissão de Gravação de Áudio do Sistema. |
| Utilitários | Oferece um temporizador Pomodoro que toca um alerta sonoro e mostra uma notificação local ao terminar uma sessão, modo de manter acordado, prevenção de repouso por inatividade, limpeza da tela e do teclado, teleprompter, espelho da câmera e esvaziamento da lixeira após confirmação. O nome do temporizador vale apenas para a sessão atual e volta ao padrão quando ela termina ou é cancelada. Na ilha recolhida, o sol indica que a tela continua ligada e o notebook indica que o repouso por inatividade está bloqueado. Ativar Manter Tela Acordada desativa o ajuste de repouso do sistema. Desativar o recurso reativa esse ajuste se o timer de Mac e tela ativos estiver parado. O ajuste continua ativo ao sair do zisla; reabra o zisla e desative o recurso diretamente para restaurar o repouso normal. Ajustes → Recursos → Ferramentas e monitoramento. Ative “Ferramentas” para usar “Mac e tela ativos com timer”; não há um interruptor separado. Abra Ferramentas e clique em “Mac e tela ativos com timer”. Defina a duração e clique em “Iniciar”. A duração padrão é de 30 minutos. Consulte o tempo restante em Ferramentas. O timer mantém a tela ligada e evita o repouso por inatividade ou com a tampa fechada mesmo se você desativar “Manter Tela Acordada”. Clique em × para encerrar antes ou espere o timer terminar. Conceda a autorização de administrador se for solicitada. A tela integrada pode desligar quando a tampa estiver fechada. O timer restaura o ajuste de repouso que alterou quando termina, quando você o cancela, quando desativa o recurso ou quando sai do zisla se “Manter Tela Acordada” estiver desativado. |
| Sistema | Mostra o estado de CPU, GPU, memória, disco, rede, temperatura e ventoinhas; libera memória e analisa caches, logs e dados temporários que podem ser removidos com segurança; inclui a saúde da bateria e os níveis de carga dos acessórios. | Os gráficos carregam o intervalo de datas escolhido; as exportações preservam o histórico completo. Configure a troca automática do modo de energia em Ajustes → Estado do sistema e limpeza → Modo de energia. |

Assim como o espelho, o teleprompter fecha pelo botão × no canto superior direito. Ao fechar o espelho ou o teleprompter, o conteúdo da ferramenta desaparece gradualmente e o da ilha aparece. A superfície permanece centralizada na horizontal enquanto a largura e a altura mudam. Com Reduzir movimento ativado, o conteúdo muda imediatamente.

**Controles de áudio e vídeo do sistema**

Ajustes → Ajustes de Áudio e Vídeo do Sistema

Os interruptores vêm ativados. Use «Ajustes → Recursos → Mixer de volume de apps» para ativar ou desativar o recurso inteiro. Nesta página, gerencie cada controle, inclusive o volume dos apps. Ative DDC/CI no menu do monitor externo. O mixer mostra apenas os controles de brilho e volume dos alto-falantes compatíveis com o monitor e a conexão. Em «Estilo de exibição», escolha «Recolhido» ou «Expandido Compacto» para o indicador de volume e brilho. A luz do teclado e o Caps Lock têm interruptores separados. Quando a ilha não pode mostrar o indicador, o macOS processa as teclas. Cada app mostra ícone, nome, controle de volume e botão de silenciar em uma linha. Monitores externos mostram o volume à esquerda e o brilho à direita na mesma linha. Os indicadores de volume e brilho seguem a prioridade «Aviso temporário». Eles substituem temporariamente o conteúdo recolhido de menor prioridade na tela correspondente e o restauram ao terminar. Há suporte para o Modo de recorte e o Modo Dynamic Island.

Pressione Control–Option–Command–X para silenciar ou reativar o microfone. Grave um novo atalho na mesma seção. Os atalhos salvos são preservados. Trocar o indicador de volume e brilho exige Monitoramento de Entrada e Acessibilidade. Os indicadores do teclado usam Monitoramento de Entrada. O mixer por app usa Gravação de Áudio do Sistema. Confira as permissões e abra os Ajustes do Sistema em Ajustes → Permissões. O anel em Ajustes → Permissões mostra o número de permissões concedidas em relação ao total. Os alertas de uso da câmera e do microfone aparecem na ilha recolhida. Os alertas leem apenas o estado de atividade. Um microfone vermelho riscado confirma que a entrada padrão está silenciada. Com o mixer aberto e o controle de silenciamento do microfone ativado, a permissão de microfone já concedida permite ver um medidor horizontal que acende conforme o volume da voz e mantém cinzas as marcas não alcançadas. A captura para ao fechar a página, desativar o controle, silenciar o microfone, bloquear a tela ou revogar a permissão. Nenhum áudio é salvo. O medidor preenche a largura disponível da linha com marcas estreitas. Use o ícone do microfone para silenciar ou reativar o som. O alerta de uso do microfone mostra um ícone branco à esquerda e apenas “Em uso” à direita, sem botão de fechar. Breves interrupções no estado de atividade não repetem o alerta. Quando a ilha está expandida, a confirmação de silenciar ou reativar o microfone aparece dentro dela. O indicador do microfone mostra o estado da entrada: desligada quando silenciada e ligada quando reativada.

Ao ajustar a iluminação do teclado, a ilha mostra o brilho. Requer um teclado cujo nível possa ser lido. Ao alternar Caps Lock, a ilha mostra o estado ativado ou desativado.
- “Espelhar notificações do sistema” (desativado por padrão, em Ajustes → Informações → Outros) espelha banners do macOS de outros apps na Ilha Dinâmica por acesso de Acessibilidade orientado a eventos, sem polling. Clique para abrir o app de origem ou pressione × para fechar; os alertas do próprio Zisla são excluídos. A página Início expandida mantém notificações recentes por 30 minutos (em pausa enquanto expandida), empilha e expande alertas da mesma origem e adiciona um botão para limpar tudo na barra de Início.

### Transferência pela rede local

1. Transferência pela rede local fica ativada por padrão. Você pode desativá-la em Ajustes → Informações → Outros → Prateleira. Na bandeja, clique com o botão direito em um arquivo, pasta ou captura guardada. Após selecionar vários itens, abra Ações. Escolha Transferência pela rede local, digite a validade do link, de 1 a 60 minutos (10 por padrão) e clique em Iniciar compartilhamento. A janela de compartilhamento abre centralizada na tela em que está o ponteiro e permanece centralizada quando o conteúdo muda de tamanho.
2. Clique em Copiar link para compartilhar o endereço. Em um iPhone, dispositivo Android ou PC Windows na mesma rede local de confiança, escaneie o código QR ou abra o link copiado no navegador e clique em Baixar. Pastas e seleções múltiplas são baixadas como ZIP.

Você pode reutilizar o link até ele expirar. Se um dos dispositivos perder a conexão com a rede local, o link fica inacessível. Se os dispositivos se reconectarem à mesma rede antes do vencimento e o Mac mantiver seu endereço, o link pode voltar a funcionar. Clique no botão de fechar na barra de título, pressione Esc ou desative o recurso para revogar o link. Os arquivos são enviados por HTTP sem criptografia.

### Colagem em sequência

Reúna textos, imagens e arquivos, inclusive cópias repetidas, e cole um item por vez na ordem em que os copiou. A colagem em sequência vem desativada. Ao encerrar a coleta e após cada colagem, a Ilha Dinâmica mostra uma prévia do próximo item e quantos ainda restam.

Ative a Colagem em sequência em Ajustes → Recursos → Mídia e arquivos. Personalize os atalhos em Ajustes → Informações → Outros.

1. Pressione uma vez o atalho “Iniciar ou parar a coleta” ou escolha “Iniciar Coleta” no ícone do zisla na barra de menus.
2. Copie os itens na ordem desejada e pressione o mesmo atalho novamente ou conclua a coleta pela barra de menus. A Ilha Dinâmica avisa quando a coleta começa ou termina e a cada item adicionado à fila.
3. Coloque o foco em um destino que aceite colagem e escolha “Colar Próximo Item” na barra de menus ou pressione seu atalho uma vez por item. Use a barra de menus ou o atalho de “Limpar Fila” para limpar os itens restantes.

Os atalhos padrão são ⌃⇧⌘D para “Iniciar ou parar a coleta”, ⌃⇧⌘P para “Colar Próximo Item” e ⌃⇧⌘R para “Limpar Fila”. Cada atalho exige Control, Shift, Command e uma letra disponível, e pode ser limpo a qualquer momento. Atalhos inválidos, conflitantes ou indisponíveis são limpos automaticamente e exibem um aviso na Ilha Dinâmica. Command+V continua sendo o atalho do sistema para colar. Para colar, conceda acesso de Acessibilidade no macOS. Command+V cola no campo atual, incluindo campos de senha e editores personalizados. A coleta ignora apps de origem excluídos nas Ações rápidas e cópias marcadas como privadas ou temporárias.

As Ações rápidas para conteúdo copiado ficam pausadas durante a coleta e voltam na primeira cópia após o término. A fila fica na memória e é esvaziada ao desativar a função. Se o destino ou a área de transferência mudar antes do envio, ou se o envio falhar, o item fica disponível para nova tentativa. Uma cópia mais recente é mantida. Cópias sobrescritas entre duas verificações não podem ser recuperadas.

### Recursos entre módulos

- **Itens fixados na mesa** — Ajustes → Recursos → Janela → Itens fixados na mesa. Clique com o botão direito em um item em “Prateleira”, “Histórico da área de transferência”, “Notas Rápidas” ou “Eventos do Calendário” e escolha “Fixar na mesa”. Arraste o cartão pelo cabeçalho. Arraste a alça no canto inferior direito ou uma borda do cartão para redimensioná-lo. As imagens mantêm as proporções originais. Arraste a prévia de um arquivo fixado para o Finder ou outro app. Selecione o texto no cartão e pressione Command+C para copiá-lo. Clique em um cartão para destacá-lo. Clique em uma área vazia da mesa para destacar todos os cartões. Se a transparência estiver ativada, ao voltar para a janela de um app, os cartões usam Liquid Glass no macOS 26 ou posterior e vidro fosco nas versões anteriores. As prévias resumidas mostram o início e o fim do texto. Clique no cartão e role dentro dele para ler o texto longo por completo. Escolha “Editar” para alterar o conteúdo completo. Ao editar texto em um cartão, pressione Command+S ou Command+Return para salvar ou Esc para cancelar. Copie com Command+C e cole com Command+V. Desfaça com Command+Z e refaça com Command+Shift+Z. Escolha “Sempre em primeiro plano” para manter o cartão na frente das janelas dos apps. Escolha “Deixar de manter no topo” para devolvê-lo à mesa. Escolha “Fechar” para remover um cartão. Desative “Itens fixados na mesa” para ocultar todos os cartões. Reative a opção para restaurá-los. Pressione Command+W para fechar o cartão. Salvar as alterações de um cartão da área de transferência atualiza o cartão e adiciona um item ao histórico. As alterações em textos da prateleira, notas e itens do calendário são salvas no original. Imagens, vídeos e outros arquivos são somente leitura.
- **Reprodução atual:** MediaRemote mostra a capa, o título, o progresso, as letras com rolagem e os controles, incluindo botões de retroceder e avançar (15 s por padrão; 5, 10, 15, 30, 60 s ou desativado em Ajustes → Informações do sistema → Intervalo de avanço e retrocesso); Core Audio identifica a fonte real de áudio como alternativa. As fontes pausadas, paradas ou silenciadas ficam ocultas.
- **Downloads do navegador:** Mostra a origem e o progresso dos downloads de Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera e Arc na tela inicial, no estado recolhido e nos avisos laterais. A presença de um arquivo `.crdownload` na pasta temporária do sistema, por si só, não exibe um cartão de download.
- **Entrada de voz:** Oferece atalhos de alternância ou de pressionar para falar, atalhos globais personalizados, reconhecimento de fala do sistema, organização local ou remota das transcrições e histórico local das gravações. O plugin oficial opcional “LipSense” (`dev.zisla.lip-reading`, desativado por padrão) executa modelos locais de leitura labial em inglês e mandarim, baixados separadamente. O LipSense executa a inferência INT8 ONNX localmente e descarrega o modelo inativo. Configure o atalho e o modo de gravação em Ajustes → Entrada de Voz. Ative o LipSense uma única vez em Ajustes → Plugins. A página Entrada de Voz mostra o status da combinação e o acesso ao modelo. O reconhecimento de fala do sistema aceita chinês e inglês. O LipSense oferece modelos de leitura labial para os dois idiomas. O modelo em chinês tem cerca de 1,1 GB e é licenciado apenas para pesquisa sem fins comerciais. Para baixar o modelo de leitura labial e o vocabulário, o zisla tenta primeiro o ModelScope se a região do Mac for China continental e o Hugging Face nas demais regiões. Se o download falhar, tenta a outra fonte. Baixe o modelo em Ajustes → Entrada de Voz. O download continua ao fechar os ajustes. Acompanhe o progresso em um cartão separado na página Início da Ilha Dinâmica Em Ajustes → Entrada de voz, escolha um idioma de reconhecimento ou siga o idioma do sistema. Baixe cada modelo de leitura labial separadamente. Com o modelo correspondente instalado e o acesso à câmera concedido, o LipSense combina áudio e leitura labial na entrada global de voz, no Glider e no Luma / Orbit. Também adiciona em Entrada de voz o modo padrão e atalhos opcionais para combinado, somente voz e somente leitura labial. Os pesos do modelo de mandarim destinam-se somente a pesquisas não comerciais.
- **Ações rápidas:** Após cada cópia, um pequeno aviso no estilo da ilha mostra uma prévia rica e ações inteligentes: abrir links, mostrar arquivos no Finder, pesquisar com um mecanismo selecionável, traduzir, calcular, criar eventos a partir de datas reconhecidas e salvar textos longos ou imagens. Após um download do navegador ou a chegada de um arquivo AirDrop, o mesmo atalho pode abrir a pasta que contém o arquivo; isso é controlado por Ações rápidas, independentemente do progresso de downloads. Reconhece URLs, caminhos de arquivos, e-mails, números de telefone, cores CSS com amostras ao vivo, operações aritméticas, datas e horários, texto em idioma diferente do sistema, trechos de código, texto simples com contagens, imagens com miniaturas e referências a arquivos. Os gatilhos são os botões de ação, o atalho adicional padrão Command+N ou uma tecla modificadora/botão lateral do mouse configurado. Também oferece um gesto de cópia rápida mantendo o botão esquerdo pressionado e clicando com o direito, desligado por padrão, uma lista de aplicações bloqueadas, controles de reconhecimento por tipo e um modo leve de lembrete.
  A opção “Avisar quando o macOS não puder abrir um app” vem ativada e requer permissão de Acessibilidade.
  Escolha o buscador em Ajustes → Ações rápidas → Buscador. Quando a região do macOS é China continental, o buscador padrão é Busca Yuanbao. Nas outras regiões, é o Google. As atualizações mantêm a escolha salva.
  As Ações rápidas incluem «Correspondência de Notas Rápidas e área de transferência»: ao copiar uma palavra-chave, buscam entradas que contenham esse texto em Notas Rápidas e no histórico da área de transferência (excluindo correspondências idênticas) conforme a Prioridade de correspondência em Ajustes → Ações rápidas (Notas Rápidas primeiro ou Área de transferência primeiro). A ação padrão copia o conteúdo encontrado para a área de transferência sem reativar as Ações rápidas, deixando você colar onde precisar.
- **Gerenciamento de CLI e Skills:** Detecta, instala, atualiza e remove CLIs comuns de IA e gerencia Skills locais em Ajustes.
- **Mascotes de desktop:** Em Ajustes → Pet, veja uma prévia dos mascotes integrados e importados. “Mascote fixo” mantém o mesmo mascote. A rotação aleatória inclui todos por padrão. Escolha quem participa em “Mascotes para o sorteio”. O sorteio ocorre à meia-noite no horário local. Em “Intervalo de troca”, escolha “Personalizado” para definir uma duração de 1 segundo a 99:59:59. O valor inicial é de 1 hora. Coloque o mascote de qualquer lado da ilha. Ao expandir a ilha em uma tela, os mascotes das outras telas permanecem no lugar. Veja a prévia do primeiro quadro antes de importar um mascote. Os mascotes ficam visíveis em uma grade de 6 colunas, com os importados primeiro e rolagem vertical dentro de uma área de 300 pontos de altura. Importe mascotes pelo topo dessa área e remova os importados nos próprios cartões. Os cartões selecionados usam a mesma superfície neutra Liquid Glass dos ajustes de aparência. A barra de rolagem interna fica visível, e as bordas superior e inferior usam os mesmos efeitos de esmaecimento e escala da página de ajustes. Na rotação aleatória, Intervalo de troca fica logo abaixo de Modo do mascote, seguido da escolha do lado. Na rotação aleatória, Selecionar Todos muda para Desmarcar Todos quando todos os pets estão selecionados. Esvaziar a seleção oculta o pet até você selecionar um novamente.
- **Atualizações:** O canal Release ou Preview selecionado resolve o código de país da saída pública de rede uma vez por execução da aplicação. `CN` consulta primeiro o appcast assinado do Gitee e tenta GitHub uma vez; outros códigos consultam GitHub primeiro e tentam Gitee uma vez. Uma consulta indisponível preserva a prioridade de Gitee. Depois, Sparkle baixa, verifica, instala e reinicia as atualizações. Alterar o canal afeta as verificações automáticas e manuais. As verificações automáticas de versão do app e dos CLIs são diárias; os CLIs compartilham uma agenda. As verificações manuais continuam disponíveis. Ajustes → Feedback e atualizações reúne comentários, links do GitHub e Gitee, política de atualização, informações de versão e ações de atualização. A linha do tempo das notas nesta página mostra 3 versões por página, com o texto no idioma selecionado entre os 17 idiomas. Ao concluir uma atualização, aparece apenas um aviso breve; abra esta página para ler as notas, cuja janela não abre mais automaticamente ao iniciar. Clique em × para cancelar o download. Quando a atualização estiver pronta, escolha “Reiniciar para concluir a atualização”. Escolha “Verificar Atualizações” no controle compacto desta página e, se houver uma nova versão, “Baixar atualização”; a verificação, o progresso do download e a reinicialização ficam nesta página, sem janelas de atualização separadas.
- **Aparência e interação:** Ajustes pode seguir o sistema ou usar aparência clara ou escura. A ilha oferece superfícies transparentes ou foscas, expansão fixada, várias telas, Spaces e telas externas sem recorte. Com o navegador em tela cheia, passe o cursor sobre a ilha para expandi-la no mesmo espaço. “Ilhas flutuantes no modo recolhido” vem desativado. No recorte ou na posição da câmera, avisos temporários, cotas e progresso de downloads aparecem em cápsulas laterais. Cada lado comporta no máximo uma cápsula. O silenciamento do microfone é um aviso temporário que segue a prioridade dos lembretes temporários e se recolhe automaticamente após a duração de retorno visual existente. Não há ícone permanente para um dispositivo silenciado. Tarefas de IA prolongadas e mídia permanecem na ilha principal. Nos dois estilos de cota, o ícone do provedor fica no centro do anel. O estilo compacto mostra apenas o anel e o ícone; o detalhado acrescenta os valores. O mascote se desloca para fora no próprio lado. As cápsulas se separam e se unem ao estilo do iPhone com pontes que afinam da ilha principal até a cápsula, espelhadas dos dois lados, e permanecem visíveis nas capturas de tela. Todas as ilhas flutuantes e pontes temporárias herdam o material recolhido escolhido — preto, vidro fosco ou Liquid Glass —, incluindo a seleção de cada tela.
- Em Ajustes → Geral → Estilo da Dynamic Island, “Aparência da Dynamic Island” oferece “Esqueumórfico” ou “Plano” (padrão); o modo esqueumórfico inclui um temporizador mecânico com tambor metálico graduado e indicador fixo, ajustável por arraste ou rolagem, preservando o formato limpo dos botões com sombreamento vítreo sutil, realces luminosos ao passar o cursor ou ativar e efeito de afundamento ao pressionar; os reflexos permanecem discretos. O tambor não altera a duração enquanto o temporizador está em execução ou pausado. “Limpar Tela” expande o preto do clique até cobrir toda a tela (instantaneamente com Reduzir movimento); “Manter Tela Acordada” esqueumórfico mantém o sol e o texto à esquerda e um fluxo luminoso dourado difuso à direita, com movimento suave contínuo só enquanto ativado e estático com Reduzir movimento. Na caixa de ferramentas no estilo skeuomórfico, os ícones de limpeza da tela, limpeza do teclado, limpeza de arquivos e Lixo ficam brancos puros em repouso. O interior dos ícones de tela, teclado e Lixo permanece transparente até o cursor passar, a ativação ou o início de uma animação.
- **Padrões:** As instalações novas habilitam os módulos de recursos por padrão. Cada recurso, indicador do estado recolhido, aviso lateral, métrica da barra de menus e comportamento de atualização pode ser ajustado independentemente; instalações existentes mantêm sua configuração.
- Com várias telas conectadas, Ajustes → Geral → Modos de tela permite escolher para cada tela o modo Dynamic Island (posição da câmera ou personalizada), o modo notch ou ocultar. Com uma tela, esse ajuste fica oculto e vale a aparência global; ao reconectar, as configurações salvas de cada tela são restauradas. Expandir a ilha, usar ações rápidas, gravar e exibir mensagens temporárias substitui apenas a ilha da própria tela. Escolha em quais telas as notificações de atividade aparecem. Escolha separadamente preto, vidro fosco ou Liquid Glass para a ilha recolhida de cada tela em que ela aparece. Telas sem uma seleção própria usam o material global.
- Em Ajustes → Notificações e bem-estar, ative “Mostrar ilha quando inativa” para exibir uma ilha com o material escolhido para o estado recolhido no modo de recorte ou na posição da câmera quando não houver atividades. Desative a opção para ocultar a ilha inativa. Ilhas em posições personalizadas continuam visíveis. Se as telas usarem modos diferentes, o ajuste indica onde se aplica.

### Ferramentas independentes e fluxos

- **Catálogo de plug-ins:** Em Ajustes → Plug-ins, pesquise links oficiais e de terceiros por nome, ID ou URL. O catálogo fica em `mac/Resources/PluginDirectory.json`. Importe uma pasta ou um ZIP. Use Testar para ver a mensagem do manifesto ou Excluir para remover o registro local. Coloque `plugin.json` na raiz da pasta. O ZIP pode conter o manifesto na raiz ou dentro de uma única pasta. Plug-ins de terceiros vinculados a repositórios GitHub, Gitee, GitLab, Codeberg, Bitbucket ou GitCode exibem um botão Star ao lado das ações para abrir o link do repositório.
- **Glider (plug-in oficial, desativado por padrão):** Ative o Glider (nome provisório) em Ajustes → Plug-ins. Por padrão, use ⌃⇧A para voz, ⌃⇧B para texto e ⌃⇧C para selecionar um alvo. O campo de texto fica centralizado abaixo da Ilha Dinâmica. O campo de texto prevê a próxima ação a partir do contexto local e do histórico; pressione Tab para preenchê-lo. Em um Mac com chip da Apple e macOS 27 ou posterior, baixe o Qwen3-VL 2B em Ajustes → Glider. A página Início da Ilha Dinâmica mostra um cartão de progresso para cada download. O Glider abre o app indicado e verifica a imagem e os controles de acessibilidade da janela de destino antes de cada etapa. Confira o status do Glider em Info de IA → Executar a tarefa. Escolha um modelo local ou canal com chave de API compatível com imagens para orientar ou operar o Mac por texto ou voz (`⌘D` com o painel em foco). Requer permissões de Gravação de Tela e Acessibilidade. O modelo recebe imagens apenas da janela de destino. As requisições de imagem bloqueiam redirecionamentos HTTP, ações sensíveis exigem confirmação por padrão e pressionar Esc uma vez fecha o Glider e encerra a tarefa somente quando o painel do Glider tem foco do teclado. Desativado por padrão. Usa o ID oficial `dev.wzz.zisla.desktop-assistant`, que manifestos locais não podem substituir. A velocidade de ação oferece Lento, Equilibrado (padrão) e Rápido. O Glider continua funcionando enquanto você usa outros apps. Esc só interrompe a tarefa quando o painel do Glider tem foco do teclado. A entrada de voz apenas transcreve, sem salvar arquivos de áudio. Protocolos compatíveis: Compatível com OpenAI, OpenAI Responses, Compatível com Anthropic e Compatível com Gemini. Ações sensíveis (enviar, submeter, excluir, comprar, compartilhar, Terminal/Ajustes/Senhas, teclas Return/Apagar/Salvar/Fechar, arrastos ou etapas marcadas pelo modelo) aguardam confirmação. A tarefa também para em entrada segura, bloqueio de tela, repouso ou troca de monitores, excluindo o Zisla da captura. Plug-ins ativados com configurações aparecem em um grupo Plug-ins abaixo de Outros. Em “Aprovação de ações”, escolha “Aprovação inteligente” (padrão) ou “Agir diretamente”. Os comandos de voz aguardam uma breve pausa para concluir a transcrição antes do envio e continuam ouvindo o próximo comando após o término até você parar ou fechar o Glider.
  - “Mostrar cursor de ação” (`showCursor`) fica ativado por padrão e indica o alvo e a etapa atual. O indicador fica fora das capturas e desaparece ao parar a tarefa, pressionar Esc ou iniciar a entrada segura.
  - Em apps compatíveis, o Glider pode agir em segundo plano. Ele envia comandos de entrada somente ao destino verificado, sem mover o ponteiro do mouse. Se não puder verificar o destino, ele para.
  - Selecione um alvo e digite “click here 10 times” ou “keep clicking here”. Durante os cliques, dê outra instrução ou use “pause”, “resume” ou “stop”. Se começar por voz, o Glider continuará ouvindo durante os cliques. Recolha o painel para silenciar o microfone.
  - Nos ajustes do Glider, clique em “Importar skill” e escolha um arquivo (`.md`/`.markdown`/`.txt`) ou uma pasta. Você pode ativar, desativar ou excluir cada skill separadamente. Use `apps` no cabeçalho YAML opcional para listar nomes ou IDs de pacote dos apps. Se ficar em branco, a skill vale para todos os apps. As skills servem apenas como dicas. As regras de segurança, privacidade e confirmação continuam em vigor.
  - Nos ajustes do Glider, adicione pacotes `.app` em “Apps bloqueados” para impedir que o Glider os capture, abra ou controle (correspondência pelo Bundle ID sem diferenciar maiúsculas de minúsculas).
- **Luma · Chat de agente** (`dev.zisla.agent-chat`) Plug-in oficial desativado por padrão. Ative em Ajustes → Plug-ins e abra pela página Luma na Ilha Dinâmica ou pela Paleta de Comandos. As ferramentas rodam automaticamente com linha do tempo expansível para entradas e resultados; quando uma tarefa exigir controle da mesa, `operate_mac` aciona o Glider automaticamente se ele estiver ativado e configurado, conforme as permissões da conversa e ajuste por conversa o esforço de raciocínio (ou desativado), o tamanho de contexto e 3 modos de permissão (Perguntar sempre / Aprovar automaticamente / Acesso total). Clique com o botão direito para renomear, agrupar por pasta do Finder ou arquivar; restaure ou exclua em “Conversas arquivadas”. Feito 100% em Swift HTTP próprio, com modelos locais, 4 protocolos remotos (Compatível com OpenAI, OpenAI Responses, Compatível com Anthropic, Compatível com Gemini) em um editor no estilo Magpie (detecção de protocolo, modelo de teste, teste por modelo, lista multimodelo, ícone personalizado/obtido, mostrar/ocultar chave de API e janela de contexto detectada), além dos gateways locais CC Switch (15721) e magpie (3425) sem copiar credenciais. As automações (tarefas agendadas) ficam acessíveis pela barra lateral do Luma: agendamento único, por intervalo (a cada N minutos), diário e semanal, com modelo, modo de permissão e opção ativar/desativar por tarefa, “Executar agora” e histórico em conversa dedicada (salvo em `Luma/sessions.json`). As conversas e os arquivos ficam neste Mac. Selecione o texto de uma mensagem para comentar ou responder, crie uma ramificação a partir de uma etapa e cole ou anexe imagens e arquivos. O atalho de nova conversa (padrão: ⌃⇧N) expande a Ilha Dinâmica e abre a nova conversa no Luma. Escolha o modelo abaixo do campo de texto. Use o + à esquerda para anexos, Captura de app e Escolher captura (seletor com encaixe no estilo Glider), e o microfone ao lado de Enviar para ditar (⌘D). Atalhos padrão para Captura de app: pressione U três vezes para o Luma e R três vezes para o Orbit. Regrave-os nos ajustes do Luma ou do Orbit (uma única tecla comum dispara com três toques, uma única tecla modificadora com dois toques e uma combinação de teclas ao pressionar; atalhos de tecla única exigem Monitoramento de Entrada e as teclas pressionadas continuam sendo digitadas no app em primeiro plano). As capturas exigem Gravação de Tela e o texto de Acessibilidade exige Acessibilidade. O campo cresce de 1 a 5 linhas e depois permite rolar o texto dentro dele.
- **Orbit · Assistentes de mesa (nome provisório)** (`dev.zisla.orbit`) Extensão oficial desativada por padrão. Ative em Ajustes → Extensões e abra o Orbit na Dynamic Island para criar bots com modelos oficiais (official.json offline) ou de terceiros (third-party.json). Cada bot mantém uma conversa contínua, “Memória de longo prazo” editável (também atualizável via `update_memory`) e avatar integrado ou imagem/GIF personalizado (anima ao trabalhar, descansa ao arquivar, respeita Reduzir movimento), além de voz, rascunhos de reunião, anexos, Captura de app / Escolher captura (seletor com encaixe no estilo Glider; padrão: pressione U três vezes para o Luma e R três vezes para o Orbit; configurável nos ajustes do Luma ou do Orbit, em que uma única tecla comum dispara com três toques e uma única tecla modificadora dispara com dois toques com Monitoramento de Entrada enquanto as teclas continuam sendo digitadas no app em primeiro plano, e uma combinação dispara ao pressionar; aplicam-se as permissões Gravação de Tela e Acessibilidade) e tarefas agendadas. Salvo localmente em SQLite em Orbit/bots.sqlite, separado do Luma. Cada bot oferece esforço de raciocínio, janela de contexto e 3 níveis de permissão, chamando `operate_mac` automaticamente via Glider quando ativo e configurado ou Computer Use integrado quando o Glider está desligado. Adicione modelos em ~/Library/Application Support/zisla/Orbit/bots/third-party.json apontando para arquivos .md relativos ou HTTPS diretos e clique em Atualizar no editor. [Guia](https://wzz6423.github.io/zisla/help.html?lang=pt-BR#guide-orbit)
- **Invert** (`dev.zisla.scroll-reverser`) Plugin oficial, desativado por padrão. Ative em Ajustes → Plugins para inverter separadamente a rolagem vertical e horizontal do mouse e do trackpad/Magic Mouse, com exclusões por app pelo PID da janela de destino (fallback para o app ativo, ID do pacote sem diferenciar maiúsculas) e um aviso em linha exibido apenas se faltar a permissão de Acessibilidade ou se a inicialização falhar.
- **Estúdio de gravação:** Abra-o pela barra de menus ou por Ajustes. Grave uma tela, janela ou região com áudio do sistema, microfone e câmera opcionais. Edite vídeo, áudio, imagens e texto em várias faixas, incluindo legendas, zooms, animações e efeitos de retrato e voz; visualize antes de exportar vídeo, GIF, Live Photo ou áudio. Alguns formatos exigem FFmpeg; a gravação HDR depende do suporte do dispositivo. Importe imagens, vídeo e áudio da prateleira para a biblioteca de mídia preservando o projeto e a linha do tempo atuais. Na linha do tempo do estúdio, Delete/Forward Delete/Command+Delete exclui os clipes selecionados; Command+A seleciona tudo, Command+C copia, Command+X recorta, Command+V cola, Command+Z desfaz e Command+Shift+Z refaz. Command+S salva o projeto. Quando um campo de texto está em foco, os atalhos de edição atuam no texto. Clique com Command para alternar a seleção de um clipe.
  Abra o teleprompter na barra de gravação e digite ou cole o roteiro. Arraste a alça superior para mover e as bordas para redimensionar. Passe o ponteiro sobre ele para ajustar a velocidade, o tamanho da fonte, o espaçamento entre linhas e a opacidade do texto e do fundo, centralizar ou espelhar o texto na horizontal. Por padrão, o painel fica fora da gravação. Marque “Gravar o teleprompter” antes de começar para incluí-lo nesta gravação de tela ou região.
- **Ferramentas de imagem, áudio e PDF:** Abra as ferramentas independentes em Ajustes. As imagens têm 9 operações locais e exportação em lote/ZIP. O áudio tem 27 operações, incluindo mixagem, normalização LUFS e tratamento de ruído, e exige FFmpeg e ffprobe. Ao rolar pela lista de operações de áudio, os rótulos e ícones diminuem no topo e aumentam na parte inferior. O PDF tem 13 operações; a conversão de Office exige LibreOffice ou OpenOffice. Nas ferramentas de imagem ou PDF, abra Adicionar marca d’água, escolha texto ou imagem e uma posição única ou repetição em toda a página. Ajuste cor (apenas texto), posição (marca única), tamanho, opacidade, rotação e espaçamento (repetição) e exporte um arquivo separado; o texto do PDF continua selecionável. A exportação com marca d’água preserva a página de destino, a posição e o zoom dos links internos do PDF.
- **Resumo diário:** Escolha entre 8 modelos e selecione as métricas em Ajustes, visualize a prévia e exporte PNG manualmente ou em um horário diário. As métricas indisponíveis não são apresentadas como um zero medido. A exportação automática é agendada para o horário escolhido e reutiliza as medições existentes do sistema.
- **Prévias de janelas:** Passe o ponteiro sobre o Dock ou alterne com Command+Tab e clique em uma prévia para ativar sua janela. As prévias seguem a ordem da mais antiga (esquerda) para a mais recente (direita), e passar o ponteiro sobre um cartão do Dock mostra temporariamente a janela na tela. Gerencie o recurso e as permissões em Ajustes.
- **Notas contextuais e reuniões:** Mantenha pressionado o atalho de nota configurado e agite o ponteiro para anexar uma nota a uma página, janela ou à área de trabalho. Eventos de calendário com links de reunião mostram uma contagem regressiva 10 minutos antes do início; entre na reunião, crie uma nota ou vincule uma nota existente. Gerencie as notas contextuais na prateleira.
- **Agitar para soltar:** Agite o ponteiro enquanto arrasta arquivos para mostrar o destino de soltura; ajuste esse gesto independentemente em Ajustes.
- **Saída de áudio e preferências do player:** Escolha um dispositivo de saída na área de mídia. Ajustes permite selecionar uma fonte automática ou um player preferido, o layout compacto de mídia e as condições de parada dos sons ambientes.
- **Cotas e redefinições de IA:** Monitoramento de IA e Ajustes mostram as cotas de contas compatíveis, os horários de amostragem e redefinição e os avisos de cota baixa, incluindo janelas 5h/7d disponíveis e orçamentos Grok Build em USD. Essas informações são separadas do histórico de tokens registrado localmente. As cotas Gemini e Claude/GPT do Antigravity têm monitoramento, exibição e alertas independentes. As cotas de conversa do Gemini App usam um Cookie da web da conta Google escolhida; o Gemini CLI continua separado. O histórico de tokens inclui o uso salvo nos bancos de dados locais de conversas do Antigravity. O monitoramento de IA mostra os bots do Rakazo Desktop em execução. O Zisla importa para Pi o histórico de tokens da instalação nativa mesmo com o aplicativo fechado. O Grok Build importa turnos concluídos de ~/.grok/sessions. As datas e os modelos originais são preservados, sem duplicar o uso em novas varreduras. O Grok Build importa inicialmente até 168 dias de uso e depois lê os novos dados com sobreposição de 24 horas. Os “Alertas de cota baixa” são temporários e fecham automaticamente. Para manter a cota visível, ative “Informações permanentes de cota” em Ajustes → AI. A opção está disponível para ilhas em posição personalizada e para Modo de recorte ou Posição da câmera com “Ilhas flutuantes no modo recolhido” ativado. A exibição permanente continua ativada quando as tarefas de IA terminam. Os controles de cota podem ser alterados mesmo sem credenciais. O status do provedor informa se é necessário entrar ou usar uma conta conectada para cobrança. Instale o aplicativo ou a CLI antes de ativar o monitoramento. Salve os Cookies do site antes de ativar a cota correspondente. O monitoramento e a exibição de Gemini e Claude/GPT no Antigravity continuam separados. Para o Gemini App, salve o Cookie de gemini.google.com/usage de qualquer conta Google que deseja monitorar; o Gemini CLI é independente. Delta e Zed compartilham o orçamento dos modelos hospedados. Em “Zed / Delta”, salve o Cookie de dashboard.zed.dev da conta que você usa no Delta. O novo Cookie substitui o anterior e define a conta monitorada no Zed e no Delta. Com o monitoramento de cotas desativado, os Ajustes mostram o estado de login detectado. GPT e Codex usam o proxy de Ajustes → Rede quando ele está ativado. Cursor aparece como Grok Build e mantém as configurações existentes. Instale ou atualize a Antigravity CLI (agy) separadamente da Gemini CLI. Consulte a cota do agy em Antigravity. O Copilot CLI e o Qoder podem usar as sessões locais. Clique no ícone de chave para autorizar o acesso à conta ou região selecionada. O Antigravity.app tem prioridade sobre o Gemini.app quando ambos estão em execução, recorrendo ao Gemini.app ou à CLI agy apenas se o Antigravity.app estiver indisponível. As cotas mensais de terceiros do Google AI Ultra conectadas aparecem separadamente como OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini e fx · Gemini (ícone de chave para autorizar o Keychain do fx); Amp · Gemini não possui endpoint local verificado. As conversas ativas do Antigravity (conversation_summaries.db, agrupando subagentes ativos ao chat raiz) e as sessões do OpenCode v2 (session_v2) são monitoradas diretamente em bancos SQLite locais somente leitura.
- **Predefinições de soltar arquivos** — As Predefinições de soltar arquivos vêm ativadas. Configure-as em Ajustes → Informações → Outros → Prateleira. Dê um nome e escolha copiar para pasta, mover para pasta, mover para o lixo, ZIP, conversão de imagens, redimensionamento de imagens, conversão de áudio ou Transferência pela rede local. Escolha uma pasta de destino para as operações que geram arquivos. Solte os arquivos na predefinição da prateleira ou da janela que aparece ao sacudir o ponteiro, ou selecione arquivos na prateleira e clique na predefinição. Mover e Lixo aceitam apenas arquivos originais. A operação de mover para o lixo pede confirmação. As referências da prateleira são removidas após uma movimentação bem-sucedida. As imagens são reduzidas proporcionalmente ao lado mais longo escolhido, imagens pequenas mantêm o tamanho e o resultado é salvo em PNG. O áudio é convertido para o formato escolhido, M4A por padrão. Transferência pela rede local abre a janela de compartilhamento. Clique em Iniciar compartilhamento para criar o link. Os arquivos de destino existentes são preservados e os novos nomes recebem números. A conversão e o redimensionamento de imagens exigem libvips em Componentes de dependência. A conversão de áudio exige FFmpeg e ffprobe.
- Clique em “Esvaziar a prateleira” na barra de ferramentas e confirme para remover todos os itens. Os arquivos originais permanecem no Finder.

- A Paleta de comandos fica ativada por padrão. Seu interruptor está em Ajustes → Recursos → Janela. Configure o atalho e Atalhos da Apple em Ajustes → Informações → Outros, a última página do grupo Informações. As escolhas e os atalhos salvos são mantidos. O atalho padrão é ⇧⌘S. Você pode registrar outro atalho global, como ⌘K. Pressione este atalho novamente ou pressione Esc para fechar a paleta de comandos. Use ↑ e ↓ para navegar e Return para selecionar. Pesquise em qualquer idioma compatível ou use pinyin chinês, como baochiliangping, bao chi liang ping ou as iniciais bclp. Selecione Manter Tela Acordada para abrir a opção correspondente em Ferramentas. Clique em × para limpar a busca e ver a lista completa. A paleta segue o ajuste de vidro fosco ou Liquid Glass da ilha, com a parte superior preta e a inferior translúcida. Para incluir a paleta aberta em uma captura, pressione o atalho de captura do Zisla e arraste para selecionar a área da paleta. [Paleta de comandos](https://wzz6423.github.io/zisla/help.html?lang=pt-BR#guide-command-palette) O botão × continua visível quando a busca está vazia. Depois de limpar, o foco permanece no campo de busca. Em Ajustes → Informações → Outros, ative Atalhos da Apple para listar os atalhos existentes neste Mac. Escolha um atalho para executá-lo.

- A ilha expandida e as superfícies de vidro compartilhadas (como a Paleta de comandos e as Ações rápidas) seguem Ajustes → Geral → Aparência nos modos Liquid Glass e Vidro Fosco: o modo Claro transita para uma base translúcida esbranquiçada mais luminosa, enquanto o modo Escuro transita para um cinza esfumaçado (com gradientes opacos correspondentes quando Reduzir Transparência está ativado).
- Em Ajustes → Geral → Estilo do Dynamic Island, “Cenários de estações, festas e cidades” (desativado por padrão) adiciona detalhes discretos nos cantos que seguem automaticamente a estação atual, festivais e o idioma do app (além de efeitos sutis do clima no campo de busca e no cabeçalho dos Ajustes quando o clima está ativo), permanecendo estático com Reduzir Movimento.
- Em Ajustes → Geral → Gestos do trackpad, os três gestos com dois dedos vêm ativados por padrão e podem ser alternados individualmente: deslizar horizontalmente no cabeçalho para alternar módulos habilitados (compatível com RTL), horizontalmente na cápsula de mídia recolhida para trocar de faixa e horizontalmente em um aviso temporário ou HUD recolhido para fechá-lo na hora. Listas roláveis, controles deslizantes e botões mecânicos nunca são interceptados e Reduzir Movimento é respeitado.

- Em Ajustes → AI → CLI e Skills, ative conforme necessário as atualizações automáticas dos CLIs instalados com suporte à verificação de versões. Em Skills, escolha os destinos e “Link simbólico” ou “Cópia de arquivos”; use “Sincronizar Skills Agora” para atualizar as cópias. Atualizações automáticas e destinos de sincronização ficam desativados em novas configurações. Os interruptores dos destinos de sincronização e dos Skills encontrados ficam no final de cada linha.
- Os destinos de sincronização de Skills abrangem o diretório de usuário padrão de cada Agent gerenciado e permanecem desativados por padrão. GLM Coding compartilha Claude Code (~/.claude/skills). Grok usa ~/.grok/skills; OpenCode usa ~/.config/opencode/skills; Pi usa ~/.pi/agent/skills.
- Em Ajustes → Informações do sistema, ative “Separado”, “Combinado” (duas linhas) ou ambos. “Ícone de status combinado” reúne bateria, Wi-Fi e uma métrica ao vivo; clique para abrir o monitoramento do sistema. Ilhas com posição personalizada também podem mostrar esses ícones.
- Em Ajustes → Rede, ative um proxy http, https, socks5 ou socks5h para comandos e verificações de atualização dos CLIs de IA, gerenciamento de dependências e ferramentas recomendadas, e downloads de mídia. O status da conexão verifica o host e a porta do proxy. Quando ativado, este proxy também é usado para consultas de cota do GPT e do Codex.
- Após copiar um comando de shell, escolha “Executar em primeiro plano” para executá-lo no Terminal ou iTerm, ou “Executar em segundo plano” para execução silenciosa. Copiar não executa o comando. A execução em primeiro plano pode solicitar permissão de Automação.

### Ordem de teclado de ações rápidas

O aviso de Ações rápidas atribui `Command+1` até `Command+9`, depois `Command+0`, na ordem atual das ações. O gatilho adicional padrão para novas configurações é `Command+N`, que executa a primeira ação; `Command+Delete` fecha o aviso. Configure o gatilho, o botão lateral do mouse e a ordem das ações em Ajustes. As atualizações mantêm todas as combinações explicitamente salvas, incluindo o antigo `Command+1`, atalhos personalizados e gatilhos apagados; somente configurações novas ou um campo de gatilho ausente adotam `Command+N`.

### Locais de salvamento

Ajustes → Local de salvamento seleciona pastas separadas para downloads, capturas de tela, ferramentas de imagem, gravações, PDF, Ações rápidas e resumos diários. As configurações novas usam por padrão subpastas de `~/Downloads`: `picture` para capturas/imagens, `video` para gravações, `pdf`, `quick` e `daily`. As ferramentas de áudio usam uma janela de exportação para escolher um arquivo ou uma pasta. Os arquivos da prateleira mantêm referências aos originais; as capturas guardadas e o estado das notas contextuais são gerenciados localmente em `~/Library/Application Support/zisla`, enquanto os projetos usam a pasta de gravação. O texto das Notas rápidas fica em Notas da Apple.

[Ajuda ao usuário e guias passo a passo](https://wzz6423.github.io/zisla/help.html?lang=pt-BR#help) — A ajuda apresenta os pontos de acesso, as etapas, as permissões e os locais de salvamento.

### Atalhos e armazenamento de capturas

Depois de fixar uma imagem, inicie outra captura e passe o ponteiro sobre a imagem fixada para ajustar a seleção à janela dela.

Os resultados do reconhecimento de texto deixam espaço abaixo do ícone e dos dois lados, e quebram linhas longas. A janela tem uma altura máxima; resultados longos podem ser rolados verticalmente dentro dela. A cópia preserva o texto completo. O ícone do resultado tem cantos arredondados. As bordas de rolagem dos resultados do reconhecimento e dos ajustes ficam desfocadas gradualmente; ao chegar ao início ou ao fim, a primeira ou a última linha fica nítida. As listas de e-mails e notas e os editores de notas da Ilha Dinâmica usam as mesmas bordas suaves de rolagem. O texto desfocado também desaparece suavemente no fundo, sem uma linha divisória visível ou corte abrupto. A transição é mais ampla nos editores de notas e também cobre o topo de cada página da Ilha Dinâmica e os dois painéis de ajustes. As janelas de resultados do reconhecimento de texto abrem no centro da área útil da tela atual. O alinhamento de capturas com janelas também inclui a janela de ajustes do zisla.

As setas usam o estilo “Afunilado” por padrão. O seletor de estilo mostra “Afunilado” à esquerda e “Linha” à direita.

A ação **Guardar na bandeja** da barra de captura fica entre **Fixar** e **Copiar**. Ela guarda a imagem final editada, incluindo anotações e capturas roláveis concluídas, na bandeja de transferência sem copiá-la para a área de transferência. O PNG e os metadados de captura, incluindo a aplicação de origem e o horário, ficam armazenados localmente em SQLite e sobrevivem a reinícios. A categoria **Capturas guardadas** mostra somente esses cartões.

A opção “Manter capturas guardadas editáveis” vem ativada por padrão. Escolha “Continuar editando” no cartão da captura na prateleira. “Aplicar edições” atualiza o mesmo item e mantém o editor aberto. Quando o ajuste está ativado, a imagem original e as anotações ficam neste Mac. Excluir a captura guardada também exclui esses dados. A cópia e a exportação usam o PNG final. Ao desativar o ajuste, novas capturas são guardadas apenas em PNG. Os originais já guardados são mantidos. Use “Conta-gotas” para capturar uma cor e copiar seu código HEX. A Ilha Dinâmica mostra “Copiado para a área de transferência” após a cópia da imagem ou da cor.

**Marca-texto** fica depois de **Pincel** e desenha um destaque translúcido; as linhas nas extremidades e os marcadores circulares são mantidos por padrão e podem ser desativados em seu menu. **Extrair** fica depois de **Desfocar** e permite extrair o assunto ou o fundo pelo macOS, além de selecionar livremente áreas arbitrárias. Vários contornos mantêm a união das áreas, com controles de Selecionar tudo e Limpar; pixels não selecionados ficam transparentes e a extração pode ser desfeita. O raio padrão dos cantos é 0. Arraste a alça de raio acima da seleção ou use o controle **Raio dos cantos**; o indicador de tamanho mostra `r`. Exportações PNG têm cantos transparentes, e voltar ao raio 0 restaura os pixels originais dos cantos.

Ao selecionar uma captura de tela, aponte para uma cor e pressione `C` para copiar seu valor HEX; o indicador de cor mostra o atalho. Após a cópia, “Copiado” substitui a dica por alguns instantes; depois, ela reaparece.

No editor de capturas ou imagens, escolha Retângulo ou Marca-texto. Pressione `Control+C` para ativar ou desativar Seleção inteligente de regiões. Passe o ponteiro sobre textos, links ou áreas retangulares detectados neste Mac para ver a prévia. Clique em um resultado. Arraste de uma linha de texto para outra para acompanhar as quebras de linha. Sem uma seleção de texto, você pode desenhar um retângulo manualmente. Nas opções de Retângulo, Raio dos cantos fica na mesma linha de cor e espessura. Os cantos são retos por padrão. A forma é preservada ao exportar PNG e ao guardar para editar depois. Após selecionar texto com a seleção inteligente, arraste as duas alças nas extremidades para ajustar o intervalo; elas se encaixam nos limites do texto. Retângulos e elipses têm borda vermelha e preenchimento transparente por padrão. Selecione a borda ou o preenchimento e use uma cor predefinida, a paleta ou o conta-gotas. Você também pode ajustar o raio arrastando a alça diretamente no retângulo selecionado. Você pode girar elipses pela alça de rotação. Ao selecionar uma seta, o controle de espessura mostra o valor atual e aplica as alterações imediatamente.

Abra “Desfoque” na barra de ferramentas do editor de capturas e escolha “Ocultação inteligente”. A busca começa imediatamente. Se não houver correspondências, “Ocultação inteligente” continua selecionada e a captura permanece inalterada. Filtre os resultados em Categorias à direita. Você pode mover ou excluir cada área separadamente. Selecione e-mail, telefone, endereço IP, endereço da Web, cartão de pagamento ou chave de acesso. Escolha Desfoque ou Mosaico e ajuste a intensidade. A análise rápida de texto roda neste Mac e somente quando você a inicia. O reconhecimento pode não encontrar algum conteúdo; confira cada marca antes de compartilhar. Copiar e exportar usam a imagem processada. Quando as capturas guardadas podem ser editadas, a imagem original e as anotações ficam neste Mac. O mosaico substitui a área coberta por blocos sintéticos opacos, sem amostrar os pixels originais.

| Contexto | Ação | Atalho padrão |
| --- | --- | --- |
| Global | Captura de tela | `Control+1` |
| Global | Captura rolável | `Control+2` |
| Editor de captura | Fixar | `Control+1` |
| Editor de captura | Guardar na bandeja | `Control+2` |
| Editor de captura | Retângulo | `Control+3` |
| Editor de captura | Elipse | `Control+4` |
| Editor de captura | Pincel | `Control+5` |
| Editor de captura | Marca-texto | `Control+6` |
| Editor de captura | Seta | `Control+7` |
| Editor de captura | Número | `Control+8` |
| Editor de captura | Texto | `Control+9` |
| Editor de captura | Desfocar | `Control+0` |
| Editor de captura | Extração | `Control+A` |
| Editor de captura | Captura rolável | `Control+B` |
| Editor de captura | Seleção inteligente de regiões | `Control+C` |
| Editor de captura | Copiar | `Enter` |
| Editor de captura | Salvar | `Command+S` |
| Editor de captura | Desfazer | `Command+Z` |
| Editor de captura | Refazer | `Command+Shift+Z` |

Os ajustes de captura mostram e registram os atalhos globais e do editor. Copiar, Salvar, Desfazer e Refazer são exibidos, mas não podem ser regravados. Os atalhos registrados pelo usuário são mantidos nas atualizações; Fixar é uma ação do editor, não um atalho global separado, e seu item de menu continua disponível.

Os atalhos padrão do editor seguem a ordem da barra: `Control+1` até `Control+9`, depois `Control+0`, `Control+A`, `Control+B` e as letras seguintes. A atribuição padrão ignora `Q`, `M`, `N` e `W`: pressionar Command por engano poderia encerrar a aplicação, minimizar uma janela, abrir outra ou fechar uma janela. Combinações registradas pelo usuário continuam permitidas.

Na atualização, os layouts antigos não modificados, incluindo o antigo layout Fixar/Guardar, passam uma vez aos padrões acima. Se algum atalho de captura foi personalizado, o layout existente é mantido; novas ações escolhem uma combinação Control livre na mesma ordem segura quando seu padrão entra em conflito. Essas combinações iniciais também podem ser regravadas.


Baterias de acessórios, catálogo de aplicativos e calendários são atualizados a cada 180 segundos em horários escalonados. Os lembretes seguem o intervalo escolhido, 45 minutos por padrão, e respondem ao despertar e ao bloqueio.

### Movimento e feedback tátil

Clique duas vezes no conteúdo de um item do histórico da área de transferência para copiá-lo; uma marca de seleção aparece brevemente na linha. Um trackpad Force Touch também pode dar uma resposta tátil suave. Adicionar ou remover um favorito exibe uma breve confirmação no topo, mesmo quando o último favorito desaparece. Notas rápidas usa a mesma seleção de vidro móvel da barra lateral dos Ajustes. Botões de ação planos mostram um fundo e encolhem ao serem pressionados; as porcentagens do mixer sem mudo têm texto com mais contraste. Os filtros da área de transferência ficam no centro da barra de título. No modo Liquid Glass, arrastá-los mostra a mesma refração de cores dos Ajustes. A página aparece ao expandir a ilha e as trocas de módulo mantêm os efeitos de deslizamento e transição gradual. Uma onda suave de cor indica a direção do fluxo de energia no painel da bateria. Com Reduzir Movimento, o fluxo fica parado enquanto as leituras se atualizam e os botões mantêm o fundo de pressão sem mudar de tamanho. Se a busca pelo nome do lugar falhar após obter a localização, o clima mantém as coordenadas; cancelar continua interrompendo a solicitação. Ao carregar mais entradas, a barra de rolagem fica sobre a lista sem reservar uma coluna vazia. Ao mudar de página, a lista volta ao topo. Excluir uma entrada faz com que ela desapareça gradualmente; com Reduzir Movimento, ela some imediatamente.

## Início rápido

Salvo indicação em contrário, execute os comandos SwiftPM e `Scripts/` abaixo no diretório `mac/`.

### Ambiente

- macOS 14 ou posterior para executar o app
- Use Xcode 27.2 (Swift 6.4.2 e SDK do macOS 27.2) com Metal Toolchain em um Mac com chip da Apple para compilar e testar no mesmo ambiente da CI.
- Opcional: `yt-dlp` e `ffmpeg`; Office para PDF também exige LibreOffice ou OpenOffice

Se `xcrun --find metal` não encontrar o compilador, execute `xcodebuild -downloadComponent MetalToolchain`.

Com Homebrew:

```bash
brew install yt-dlp ffmpeg
brew install --cask libreoffice
```

### Executar pelo código-fonte

```bash
swift run zisla
```

A aplicação inicia como um acessório da barra de menus. Mova o ponteiro para a área de 6 px no centro superior da tela atual para expandi-la, ou escolha “Mostrar ilha” no ícone da barra de menus.

Para testar um intervalo de 5 segundos na compilação de depuração, execute `ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make run` na raiz do repositório, ative “Rotação aleatória” e selecione pelo menos dois mascotes. Execute `make update` sem a variável para restaurar o intervalo salvo.

### Registrar o desempenho

Execute na raiz do repositório no macOS com Python 3. Inicie a versão de depuração com `make run` ou abra a versão oficial instalada. Sem processos correspondentes, o script registra `waiting` e acompanha os próximos inícios e reinícios.

```bash
python3 -B mac/Scripts/monitor-performance.py --variant debug --output ~/Desktop/zisla-debug.jsonl
python3 -B mac/Scripts/monitor-performance.py --variant release --interval 2 --samples 60 --output ~/Desktop/zisla-release.jsonl
```

Omita `--variant` para registrar as duas versões. Só a seleção por versão acompanha reinicializações. `--pid 12345` registra um processo em execução cujos dados podem ser lidos e seus descendentes. A captura termina se o processo encerrar ou se seu PID for reutilizado. O intervalo padrão é um segundo; `--samples` limita as janelas. `Ctrl+C` ou `SIGTERM` encerra a captura. As pastas superiores são criadas, arquivos existentes são recusados e novos registros têm acesso exclusivo do proprietário (`0600`).

O campo `total_fields` nos metadados lista as métricas agregadas em `totals`.

O JSONL contém metadados e amostras com data e hora, gravadas imediatamente, por processo e com totais: uso de CPU (100% = um núcleo), tempo de CPU, ciclos, instruções, CPI do intervalo (ciclos por instrução), memória residente/física/bloqueada/virtual/máxima, totais e taxas de leitura/escrita em disco, escritas lógicas, variações e taxas TCP/UDP, threads/threads ativas, prioridade, falhas de página/entradas de páginas, trocas de contexto, chamadas Mach/Unix, mensagens IPC e despertares. `libproc` fornece as métricas dos processos e converte os ticks CPU Mach em segundos; `nettop` fornece as variações de rede no intervalo configurado.

Contadores indisponíveis, linhas de rede ausentes e totais incompletos usam `null`; os erros são mantidos. CPI depende do hardware e do macOS. Descendentes são redescobertos a cada intervalo; serviços separados/XPC e processos que terminam entre amostras não são totalmente atribuídos. GPU, FPS e potência em watts não estão disponíveis. A captura adiciona carga. Os registros contêm caminhos dos executáveis, sem argumentos nem endereços de rede.

### Compilar uma `.app`

```bash
Scripts/generate-icon.sh
Scripts/build-app.sh
open "dist/zisla.app"
```

Para incluir auxiliar oficial `yt-dlp`:

```bash
Scripts/fetch-yt-dlp.sh
Scripts/build-app.sh
```

`fetch-yt-dlp.sh` baixa uma versão autônoma oficial fixa de `yt-dlp_macos`, verifica o arquivo oficial `SHA2-256SUMS` e testa a imitação de navegador offline antes de instalá-la em `Tools/yt-dlp`. Essa versão inclui `curl_cffi` e curl-impersonate; o Homebrew instala curl-impersonate como dependência de sua fórmula yt-dlp. O Zisla verifica essa capacidade antes de substituir um Helper gerenciado e mantém a versão existente se a validação falhar.

## Integração de IA

### Detecção automática

zisla lê o estado público ou local estável de sessões das ferramentas compatíveis e extrai somente os eventos estruturados e metadados locais necessários para determinar o estado das tarefas. Não lê prompts nem o conteúdo das respostas.

| Ambiente | Detecção automática |
| --- | --- |
| OpenAI / Anthropic | Codex CLI e Desktop, Claude Code e ambientes anfitriões |
| GitHub / Google / xAI | GitHub Copilot CLI e VS Code, Gemini CLI e Desktop e Grok CLI |
| Independentes e regionais | Pi, Kimi Code, Qwen Code, Qoder, ZCode Desktop e CLI, TRAE, OpenCode, Harnext/Harness e WorkBuddy |

A espera por aprovação ou resposta do usuário aparece em amarelo, erros de ferramentas ou comandos em vermelho e execução normal em verde; fontes simultâneas são agrupadas nessa ordem: vermelho, amarelo, verde. O sidecar de execução Qwen é considerado ativo apenas enquanto seu PID está vivo, evitando informações antigas após sua saída.

Se uma aplicação de chat para desktop não persiste eventos estruturados de atividade, o sistema não consegue distinguir de forma confiável uma aplicação aberta e ociosa de um modelo gerando conteúdo. Essas ferramentas, incluindo ChatGPT, devem usar o hook `zislactl` abaixo; zisla não simula atividade com um processo residente.

### Protocolo local `zislactl`

`zislactl` grava o estado das tarefas e o histórico de uso em SQLite:

```text
~/Library/Application Support/zisla/ai-state.sqlite
```

O histórico de uso sobrevive aos reinícios da aplicação, às atualizações por substituição e à limpeza de tarefas. Só é perdido quando o usuário exclui os dados da aplicação manualmente.

Exemplo:

```bash
swift run zislactl update \
  --id build-42 \
  --provider claude \
  --title "Refactor index" \
  --progress 68 \
  --detail "17/25"

swift run zislactl usage \
  --provider claude \
  --input-tokens 12400 \
  --output-tokens 2100 \
  --model claude-opus-4-8

swift run zislactl finish --id build-42 --detail "Complete"
```

Os fornecedores canônicos incluem `claude`, `codex`, `gemini`, `grok`, `gpt`, `copilot`, `kimi`, `qwen`, `coder`, `zcode`, `trae`, `opencode`, `pi`, `harness` e `doubao`; aliases comuns são normalizados automaticamente. Chame-o a partir de qualquer hook de ferramenta, wrapper de shell ou script de tarefa.

A lista de execuções de IA e o estado recolhido usam o logotipo oficial de cada ferramenta para identificar sua fonte.

Veja protocolo na [referência CLI](Docs/cli-reference.md).

Os cartões de status enviados pelo zislactl aparecem diretamente na aba Início da ilha, com uma ação rápida opcional.

A opção “Aprovação e resposta rápida de IA na ilha” (Ajustes → IA) fica desativada por padrão. Ao ativá-la, tarefas de IA em espera (`blocked`) exibem controles de Permitir, Recusar e resposta rápida que enfileiram respostas estruturadas localmente para hooks do `zislactl`, sem ler prompts nem corpos de resposta.

## Progresso de downloads do navegador

zisla escuta as informações públicas de progresso de arquivos do macOS no diretório Downloads e combina extensões de arquivos temporários, atributos estendidos da origem do download e informações dos navegadores em execução para identificar a fonte. Não lê bancos de histórico de navegador nem faz requisições de rede para identificar o progresso; o indicador de conclusão fica visível por cerca de três segundos. Ações rápidas usa a mesma fonte de eventos e oferece Abrir pasta depois que uma transferência bem-sucedida chega à localização final. A duração do aviso segue o ajuste de Ações rápidas, e o aviso de cópia ou transferência mais recente substitui o anterior.

A extensão compartilhada .part é atribuída ao Firefox após uma verificação em segundo plano dos identificadores de arquivo abertos para escrita. Se a inspeção de processos estiver indisponível, o Firefox precisa estar em execução. Quando o arquivo temporário desaparece, o cartão é ocultado após cerca de 0,5 segundo, mantendo os dados para uma confirmação posterior de conclusão.

## Downloader

Executáveis são procurados nesta ordem:

1. `zisla.app/Contents/Helpers/yt-dlp`
2. `/opt/homebrew/bin/yt-dlp`
3. `/usr/local/bin/yt-dlp`
4. `~/.local/bin/yt-dlp`

A URL é passada para `Process` como um valor argv separado, em vez de passar por um shell. A configuração de execução e os plugins são ignorados, `--exec` é desativado, os limites de um único item são aplicados e o arquivo final é verificado para garantir que permaneça no diretório autorizado.

Sem `ffmpeg`:

- O vídeo prefere faixas de vídeo AVC/MP4 e áudio M4A, depois as encapsula em MP4 com AVFoundation; formatos de arquivo único são mantidos como estão.
- O áudio prefere M4A e, caso contrário, mantém o formato de áudio original.
- Se yt-dlp recebe HTTP 412, não encontra um formato ou está indisponível localmente, Bilibili usa sua API de somente leitura para obter faixas DASH e segue o mesmo caminho de encapsulamento nativo sem instalar outra ferramenta.

## Notas

As notas Markdown na ilha usam Notas da Apple como única fonte de dados. Você pode criar, visualizar, editar e excluir notas existentes, em vez de apenas adicionar novas notas.

- **Lista:** Ao entrar, JXA (`osascript -l JavaScript`) lê títulos e datas de modificação das notas não excluídas e ordena pela modificação mais recente. Voltar de Notas atualiza a lista; notas em Apagadas recentemente ficam ocultas. Selecione uma nota para editá-la, atualize a lista, crie uma nota ou exclua-a pelo menu de contexto.
- **Ver e editar:** AppleScript lê o `plaintext` da nota selecionada, que é a fonte Markdown, para o editor. O `TextEditor` nativo grava as mudanças após cerca de 0,8 segundo de inatividade para evitar uma chamada AppleScript a cada tecla. Novas notas são criadas em Notas da Apple e selecionadas.
- **Prévia:** O analisador de blocos integrado renderiza títulos, listas não ordenadas/ordenadas/de tarefas, citações, blocos de código delimitados, separadores, negrito, itálico, código em linha, tachado e links como `AttributedString`.
- **Armazenamento:** A fonte Markdown é armazenada como texto comum no `body` da nota, com escape HTML e linhas em branco preservadas. Ler `plaintext` restaura a fonte; Notas da Apple exibe texto simples em vez de renderizar Markdown.
- **Permissões:** A primeira leitura ou escrita solicita a autorização de automação macOS para Notas da Apple; uma recusa retorna um aviso de falha na lista ou no editor.

O módulo Notas não mantém uma segunda cópia local; Notas da Apple é o armazenamento de dados.

## Permissões e privacidade

- **Calendário:** As permissões de Calendário e Lembretes são solicitadas separadamente na primeira entrada; eventos e lembretes são atualizados após criação, exclusão ou conclusão.
- **Localização:** O clima solicita a localização atual uma única vez e não faz rastreamento contínuo; outros locais podem ser pesquisados, salvos e removidos em Ajustes.
- **Arquivos e downloads:** Diretórios selecionados pelo usuário usam marcadores de escopo de segurança; a transferência de arquivos não copia o original.
- **Área de transferência:** Instalações novas habilitam o histórico e Ações rápidas (que controlam a detecção local de links) por padrão, com controles independentes. Em cada `changeCount`, no máximo um link é reconhecido localmente; parâmetros de consulta não são registrados e nenhuma API de limpar, declarar tipo ou escrever é chamada, portanto a área de transferência universal não é substituída.
- **Ações rápidas:** Quando habilitadas, executam localmente em cada `changeCount` e também tratam downloads do navegador concluídos e arquivos AirDrop recebidos. O gatilho rápido pode usar Monitoramento de Entrada para teclas modificadoras isoladas e botões laterais do mouse; o gesto de cópia rápida opcional também envia um ⌘C sintético e exige Acessibilidade. O reconhecimento nunca se conecta à rede; abrir links, pesquisar, traduzir e salvar só ocorre após um clique ou acionamento explícito. A lista de aplicações bloqueadas e os controles por tipo regulam os avisos de cópia; o controle de Ações rápidas também regula os avisos de transferências concluídas.
- **Estado de IA:** A detecção automática lê apenas os eventos estruturados e metadados locais de atividade necessários para determinar o estado das tarefas.
- **Voz:** Microfone e reconhecimento de fala só são acessados após uma ação explícita do usuário. Gravações, transcrições brutas e texto organizado são gerenciados localmente; o texto organizado é enviado somente ao modelo local, fornecedor remoto ou perfil CLI selecionado, e credenciais remotas são mantidas em um banco privado.
- **Bluetooth e dispositivos:** Os níveis de bateria de acessórios e dispositivos móveis Apple confiáveis são lidos apenas quando a vista Bateria em Sistema está aberta.
- **Câmera e Monitoramento de Entrada:** O espelho e a prévia/gravação de câmera do estúdio solicitam acesso à câmera. Gerencie o acesso do LipSense à câmera em Ajustes → Permissões. Sons do teclado, estatísticas de digitação, limpeza do teclado e gatilhos de modificadores isolados/botões laterais usam Monitoramento de Entrada; as estatísticas ficam locais e os controles são independentes.
- **Tela e áudio do sistema:** Capturas, gravações e prévias de janelas leem o conteúdo da tela com a permissão de Gravação de Tela. A gravação salva as fontes selecionadas localmente; o acesso opcional a microfone/câmera é solicitado somente para fontes habilitadas. O mixer exige macOS 14.4+ e Gravação de Áudio do Sistema e usa taps locais de Core Audio.
- **Downloads do navegador:** São consultados o progresso público dos arquivos, os arquivos temporários de download e as informações de processos locais com identificadores de arquivo abertos para escrita. As consultas usam as APIs libproc do macOS em segundo plano. O histórico do navegador e o conteúdo das páginas não são lidos.
- **Mídia:** MediaRemote fornece metadados e o estado de saída dos processos Core Audio confirma a reprodução. MediaRemote é um framework privado, portanto a compilação atual não é adequada para envio direto ao Mac App Store; se faltarem metadados, usa-se a aplicação de áudio ativa. A busca de letras e créditos completos envia o título e o artista ao LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music e QQ Music conforme necessário.
- **Rede:** As previsões consultam China Weather, Open-Meteo e MET Norway conforme a região, recorrendo a outras fontes quando faltam dados. Os alertas oficiais são obtidos separadamente de China Weather ou WeatherKit. O canal de atualização resolve o código de país da saída pública uma vez por execução via `ipinfo.io/country`: `CN` usa Gitee e depois GitHub, outros códigos usam GitHub e depois Gitee, e uma consulta indisponível mantém Gitee primeiro. A alternativa Bilibili usa informações de vídeo de somente leitura, URLs de reprodução e seu CDN de mídia; reconhecer links da área de transferência não usa rede. As verificações habilitadas de cotas contatam os fornecedores selecionados; tradução, edições de gravação por IA e limpeza de transcrições opcionais contatam o modelo ou CLI selecionado. O reconhecimento de fala pode usar serviços Apple conforme o suporte do sistema/idioma. Instalar ou atualizar dependências e CLIs, consultar IP público e executar ações de rede explicitamente escolhidas pelo usuário também gera requisições.
- **Automação:** Notas usa AppleScript/JXA para listar, visualizar, editar, criar e excluir notas de Notas da Apple. Exige autorização de automação, não usa a rede e mantém os dados em Notas da Apple.

## Testes

```bash
swift test
```

## Documentação

- [Projeto de arquitetura e desempenho](Docs/architecture.md)
- [Referência de integração CLI](Docs/cli-reference.md)
- [Projeto de assinatura e publicação](Docs/releasing.md)
- [Dependências incluídas no repositório (inglês)](../../../../mac/Vendor/README.md)
- [Avisos de terceiros (inglês)](../../../../mac/Resources/ThirdPartyLicenses/README.md)

## Limitações do sistema

- macOS não oferece uma API pública de Dynamic Island; o recorte físico é inferido de `safeAreaInsets` e da área auxiliar superior, enquanto telas sem recorte usam a mesma simulação de sobreposição personalizada.
- Vídeos DRM, janelas de login, tela bloqueada e algumas aplicações exclusivas em tela cheia podem não expor os dados de reprodução nem permitir uma sobreposição.
- Aplicações sem integração com a central de mídia do sistema ainda podem expor sua fonte de áudio, mas não garantem título, capa ou progresso; vídeos pausados, parados e silenciados são ocultados intencionalmente.
- Um navegador deve publicar progresso de arquivos macOS ou usar arquivos temporários reconhecíveis em Downloads para que zisla mostre uma porcentagem.
- Saúde da bateria, temperatura, potência ao vivo e níveis dos acessórios dependem do hardware, do método de conexão e dos dados expostos pelo macOS; campos ausentes são mostrados como indisponíveis.
- A conversão de Office para PDF exige LibreOffice ou OpenOffice; as demais operações PDF executam localmente.
- Os pacotes não são notarizados e podem exigir **Abrir Mesmo Assim** no primeiro início. As versões estáveis usam um único certificado autoassinado para preservar as permissões macOS nas atualizações posteriores; Sparkle verifica separadamente cada atualização com a chave pública EdDSA incorporada antes de extrair, substituir e reiniciar a aplicação.

## Licença

[PolyForm Noncommercial License 1.0.0](../../../../LICENSE.md). O uso não comercial é permitido; vender este software ou fazer qualquer outro uso comercial é proibido.
