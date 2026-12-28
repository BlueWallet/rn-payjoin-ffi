// A BIP77 session between a sender and a receiver that both live in this app,
// through the directory and relay named in e2e.config.json. It tests the
// bindings and the transport, not payjoin: the receiver adds no input, the
// coins are made up, the "signature" below is filler and nothing is broadcast.
import * as pj from 'rn-payjoin-ffi';

import config from './e2e.config.json';

// Receiver's address and script: p2wpkh of twenty 0x11 bytes.
const RECEIVER_ADDRESS = 'bc1qzyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3h8ffkz';
const RECEIVER_SCRIPT = '00141111111111111111111111111111111111111111';
// One made-up 100000 sat input; 15000 sat to the receiver, 84000 sat change.
const ORIGINAL_PSBT =
  'cHNidP8BAHECAAAAAUREREREREREREREREREREREREREREREREREREREREREAAAAAAD9////Apg6AAAAAAAAFgAUEREREREREREREREREREREREREREgSAEAAAAAABYAFDMzMzMzMzMzMzMzMzMzMzMzMzMzAAAAAAABAR+ghgEAAAAAABYAFCIiIiIiIiIiIiIiIiIiIiIiIiIiAQhrAkdVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVASECZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmYAAAA=';
const V1_URI = 'bitcoin:bc1qzyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3h8ffkz?amount=0.00015&pj=https://example.com/pj';

const OHTTP_BODY_SIZE = 8192;

export type Result = { ok: boolean; steps: string[]; error?: string };

const persister = () => {
  const events: string[] = [];
  return { save: (event: string) => void events.push(event), load: () => events.slice(), close: () => {} };
};

const hex = (bytes: ArrayBuffer) => Array.from(new Uint8Array(bytes), b => b.toString(16).padStart(2, '0')).join('');

const post = async (request: pj.Request): Promise<ArrayBuffer> => {
  if (request.body.byteLength !== OHTTP_BODY_SIZE) throw new Error(`request body is ${request.body.byteLength} bytes`);
  const response = await fetch(request.url, { method: 'POST', headers: { 'Content-Type': request.contentType }, body: request.body });
  if (!response.ok) throw new Error(`relay answered ${response.status}`);
  return response.arrayBuffer();
};

const payjoin = async (step: (name: string) => void) => {
  try {
    new pj.SenderBuilder(ORIGINAL_PSBT, pj.Uri.parse(V1_URI).checkPjSupported());
    throw new Error('a v1 endpoint was accepted');
  } catch (e) {
    if (!pj.SenderInputError.UnsupportedPjVersion.instanceOf(e)) throw e;
  }
  step('v1 endpoint rejected');

  const keys = await (await fetch(`${config.directory}/.well-known/ohttp-gateway`)).arrayBuffer();
  const receiverLog = persister();
  const receiver = new pj.ReceiverBuilder(RECEIVER_ADDRESS, config.directory, pj.OhttpKeys.decode(keys)).build().save(receiverLog);
  const bip21 = receiver.pjUri().asString();
  step('receiver session opened');

  const senderLog = persister();
  const sender = new pj.SenderBuilder(ORIGINAL_PSBT, pj.Uri.parse(bip21).checkPjSupported()).buildRecommended(250n).save(senderLog);
  const sent = sender.createV2PostRequest(config.relay);
  const polling = sender.processResponse(await post(sent.request), sent.ohttpCtx).save(senderLog);
  step('sender posted the original');

  const fetched = receiver.createPollRequest(config.relay);
  const arrived = receiver.processResponse(await post(fetched.request), fetched.clientResponse).save(receiverLog);
  if (!pj.InitializedTransitionOutcome.Progress.instanceOf(arrived)) throw new Error('the original did not reach the receiver');
  const provisional = arrived.inner.inner
    .applyBroadcastSuitability(undefined, true)
    .save(receiverLog)
    .checkInputsNotOwned({ callback: () => false })
    .save(receiverLog)
    .checkNoInputsSeenBefore({ callback: () => false })
    .save(receiverLog)
    .identifyReceiverOutputs({ callback: script => hex(script) === RECEIVER_SCRIPT })
    .save(receiverLog)
    .commitOutputs()
    .save(receiverLog)
    .commitInputs()
    .save(receiverLog)
    .applyFeeRange(1n, 20n)
    .save(receiverLog);
  const proposal = provisional.finalizeSignedProposal(provisional.psbtToSign()).save(receiverLog);
  const answered = proposal.createPostRequest(config.relay);
  proposal.processResponse(await post(answered.request), answered.clientResponse).save(receiverLog);
  step('receiver posted the proposal');

  const poll = polling.createPollRequest(config.relay);
  const outcome = polling.processResponse(await post(poll.request), poll.ohttpCtx).save(senderLog);
  if (!pj.PollingForProposalTransitionOutcome.Progress.instanceOf(outcome)) throw new Error('the proposal did not reach the sender');
  if (!outcome.inner.psbtBase64 || outcome.inner.psbtBase64 === ORIGINAL_PSBT) throw new Error('the proposal is not a new PSBT');
  step('sender received the proposal');

  const state = pj.replaySenderEventLog(senderLog).state().tag;
  if (state !== 'Closed') throw new Error(`sender session is ${state} after the proposal`);
  step('sender session closed');
};

export const run = async (): Promise<Result> => {
  const steps: string[] = [];
  try {
    await payjoin(name => steps.push(name));
    return { ok: true, steps };
  } catch (e) {
    return { ok: false, steps, error: String((e as Error)?.message ?? e) };
  }
};

export const report = (result: Result) =>
  fetch(config.sink, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(result) }).catch(() => {});
