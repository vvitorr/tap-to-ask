# AI-Powered Visual Assistant — Design

Data: 2026-12-04 · Estado: a aguardar aprovação

## 1. Intenção
Demo de portfólio: app iOS no iPhone 13 que vê pela câmara, deteta objetos em tempo real e deixa o utilizador conversar por voz sobre o que vê ("Ask What You See"). O iPhone deixa de ter outro uso, serve de dispositivo dedicado. O valor para o portfólio está em mostrar IA no dispositivo + backend + LLM multimodal, bem arquitetados.

## 2. Objetivos
- Caixas, etiqueta, confiança e tracking em tempo real (≥15 fps no iPhone 13).
- Tocar num objeto (ou perguntar por voz) e obter identificação/explicação de **qualquer** coisa, mesmo fora das classes do detetor.
- Voz in/out, resposta em texto e áudio, conversa com contexto visual.
- OCR ("lê esta etiqueta").
- Arquitetura explicável numa entrevista: cada peça onde faz sentido.

## 3. Não-objetivos (v1)
- Assistente especializado em redes / RAG sobre documentação Cisco (decisão: assistente geral).
- Detetor de vocabulário aberto (YOLO-World): melhoria futura.
- Deteção de alterações no ambiente: fora da v1.
- Publicação na App Store, contas de utilizador, multi-dispositivo.

## 4. Anti-objetivos
- Chave da API do LLM dentro da app.
- Enviar vídeo contínuo ao LLM (custo, latência).
- Demo que só funciona com tudo perfeito: a deteção local tem de funcionar sem rede.

## 5. Restrições
- iPhone 13 (A15, 4 GB RAM), Mac M3 como backend e máquina de desenvolvimento.
- Conta Apple gratuita: app instalada expira em 7 dias, reinstalar do Xcode.
- Backend alcançável na mesma rede local (HTTP em LAN, exceção ATS local).
- Custo do LLM por imagem: só recortes/frames escolhidos.

## 6. Abordagens consideradas
- **A. Tudo no iPhone** (LLM chamado diretamente): mais rápida, mas sem backend e com a chave na app.
- **B. Híbrido completo desde o início** (iPhone cliente fino): deteção com atraso de rede, demo depende do Mac, risco alto cedo.
- **C. Híbrido incremental** — **escolhida pelo Vitor**: deteção e OCR no iPhone, LLM e contexto no backend. Demo de câmara cedo (Sprint 1–2), backend no Sprint 3.

## 7. Decisões do Vitor
- Objetivo: demo/portfólio.
- Abordagem C.
- Assistente geral, "detetar tudo" em duas camadas:
  1. Tempo real no iPhone: YOLO (80 classes COCO) via Core ML, com caixas, confiança e tracking.
  2. Qualquer coisa sob toque ou pergunta: a app recorta a zona, o backend envia ao LLM multimodal.

## 8. Arquitetura
```
iPhone (SwiftUI)                          Mac (FastAPI)
 AVFoundation ─► YOLO Core ML ─► tracking   POST /ask   (recorte + frame + pergunta + session_id)
 Vision OCR                                  └► LLM multimodal (chave só aqui)
 Speech (STT) ──► pergunta ───────────────►  resposta em streaming (SSE)
 AVSpeechSynthesizer ◄── texto ◄───────────  histórico por session_id
```
- **iPhone:** captura, deteção, tracking, OCR (Vision), STT (Speech framework), TTS (AVSpeechSynthesizer), UI com overlay de caixas.
- **Backend:** FastAPI, endpoint `/ask` com streaming, memória de conversa por sessão, chave do LLM em variável de ambiente. OpenCV só se for preciso (ex.: pré-processar recortes). WebSockets só se o streaming SSE não bastar.
- **Contexto visual:** cada pergunta leva a lista de deteções atuais (classe, caixa, confiança), o recorte do objeto selecionado e um frame reduzido.

## 9. Fluxo
1. Abrir app, câmara ativa. 2. YOLO deteta e desenha caixas/confiança, tracking mantém IDs. 3. Utilizador toca num objeto ou fala. 4. App recorta, junta deteções e pergunta. 5. Backend consulta o LLM, devolve em streaming. 6. App mostra texto e fala a resposta. 7. Perguntas seguintes reutilizam a sessão.

## 10. Roadmap (do documento original)
1. Câmara + app. 2. Deteção + caixas + tracking + OCR. 3. Backend + LLM. 4. Voz. 5. Integração, histórico, otimização.

## 11. Critérios de sucesso
- Demo gravável de 60 s: apontar, caixas em tempo real, tocar num objeto fora do COCO, ouvir a explicação.
- Deteção funciona offline.
- Repositório com README, diagrama e instruções para correr.

## 12. Calls minhas (a rever)
- Modelo: YOLO11n ou YOLOv8n exportado para Core ML (via ultralytics, com NMS), escolha final após medir fps.
- Tracking: Vision `VNTrackObjectRequest` ou tracker IoU simples, o que ficar mais estável.
- LLM (decisão do Vitor: Gemini ou Groq): backend com interface de fornecedor trocável por variável de ambiente (`LLM_PROVIDER`, `LLM_MODEL`). Por defeito Gemini (melhor compreensão de imagem, nível gratuito generoso); Groq com um modelo de visão como alternativa mais rápida. Ligado só no backend, chaves em `.env` fora do Git. Nomes exatos dos modelos confirmados nas docs no momento da implementação.
- Privacidade: no nível gratuito, os fornecedores podem usar os pedidos para melhorar produtos. Como as imagens mostram o ambiente do Vitor, a app avisa antes do primeiro envio e só envia recortes/frames sob ação do utilizador.
- STT on-device em pt-PT e en; TTS com voz do sistema.
- Streaming por SSE em vez de WebSocket.
- Descoberta do backend por IP configurável na app (Bonjour fica opcional).
- Projeto Xcode e repositório Git novos; backend na mesma repo, pasta `backend/`.

## 13. Deixado ao construtor
Estrutura de módulos Swift, prompts do sistema, formato exato do payload, testes e ferramenta de geração do projeto Xcode.
