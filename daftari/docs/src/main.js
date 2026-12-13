// Composition Root: المكان الوحيد الذي تُعرف فيه التنفيذات الحقيقية وتُحقن في الطبقات الداخلية
import { IdbKv, statePort, sessionPort, platform } from './infrastructure/browser.js';
import { SupabaseGateway } from './infrastructure/supabase.js';
import { AppState, createUseCases } from './application/useCases.js';
import { Session, SyncService } from './application/sync.js';
import { mount } from './presentation/controller.js';

const kv = new IdbKv(), gateway = new SupabaseGateway(window.CONFIG);
const state = new AppState(statePort(kv), await kv.get('state'));
const session = new Session(gateway, sessionPort(kv));
await session.restore();
const sync = new SyncService(state, session, gateway, platform);
const uc = createUseCases({ state, session, sync, remote: gateway, cache: kv, platform });
mount({ root: document.getElementById('app'), state, session, sync, uc });
navigator.serviceWorker?.register('sw.js');
