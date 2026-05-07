import type { DeviceRecord, RequestRecord } from "./types";

// In-memory store. Single user, single process; no concurrency concerns.
class Store {
  private requests = new Map<string, RequestRecord>();
  private devices = new Map<string, DeviceRecord>();

  // --- Requests ---
  putRequest(r: RequestRecord): void {
    this.requests.set(r.id, r);
  }
  getRequest(id: string): RequestRecord | undefined {
    return this.requests.get(id);
  }
  deleteRequest(id: string): boolean {
    return this.requests.delete(id);
  }
  listRequests(): RequestRecord[] {
    return Array.from(this.requests.values());
  }
  clearRequests(): void {
    this.requests.clear();
  }

  // --- Devices ---
  upsertDevice(token: string, registeredAtMs: number): void {
    this.devices.set(token, { fcmToken: token, registeredAtMs });
  }
  removeDevice(token: string): boolean {
    return this.devices.delete(token);
  }
  listDeviceTokens(): string[] {
    return Array.from(this.devices.keys());
  }
}

export const store = new Store();
