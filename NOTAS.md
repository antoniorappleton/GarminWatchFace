# Notas: dúvidas e esclarecimentos

## 2026-12-15: "appleton" a piscar com notificações

**Pedido:** com notificações, a assinatura `appleton` pisca, como o sinal dos outros estilos.

**Feito:** no Navy já piscava o triângulo das 12h e no Zulu o sol da serra; o Surf e o Stencil
não tinham sinal. Agora, nesses dois, `appleton` apaga-se nos segundos ímpares enquanto houver
notificações por ver. Em repouso, `onPartialUpdate` redesenha só essa área; no Stencil volta a
desenhar os ponteiros dentro dela, porque o dos minutos pode passar por cima de `appleton`.
No Surf, se a assinatura estiver desligada nas definições, não há sinal.

`bin/taticonavy.iq` gerado com a chave do OneDrive (ID `bb6ce6da…`).

**Por testar no relógio:** o piscar em repouso (o simulador não tem notificações).
**Para publicar:** "Upload New Version" com `bin/taticonavy.iq`.
