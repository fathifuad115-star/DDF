/**
 * المنافذ (Ports): عقود صغيرة ومنفصلة (Interface Segregation) تحدد ما تحتاجه طبقة application من الخارج.
 * التنفيذ الفعلي في infrastructure، والاختبارات تستبدله بنسخ في الذاكرة (Liskov).
 * @typedef {{ save(data: object): Promise<void> }} StatePort
 * @typedef {{ get(): Promise<object|null>, set(session: object|null): Promise<void> }} SessionPort
 * @typedef {{ login(email: string, password: string): Promise<object>, refresh(session: object): Promise<object> }} AuthPort
 * @typedef {{ push(table: string, row: object, token: string): Promise<void>, pull(table: string, token: string): Promise<object[]>, statement(shareToken: string): Promise<object|null> }} RemotePort
 * @typedef {{ get(key: string): Promise<any>, set(key: string, value: any): Promise<void> }} CachePort
 * @typedef {{ uuid(): string, now(): Date, online(): boolean, randomToken(): string, sha256(text: string): Promise<string> }} PlatformPort
 */
export {};
