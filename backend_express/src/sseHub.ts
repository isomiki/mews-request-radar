import type { Response } from "express";

type Client = { id: number; res: Response };

class SseHub {
  private clients: Client[] = [];
  private nextId = 1;
  private heartbeat: NodeJS.Timeout | null = null;

  attach(res: Response): number {
    res.setHeader("Content-Type", "text/event-stream");
    res.setHeader("Cache-Control", "no-cache, no-transform");
    res.setHeader("Connection", "keep-alive");
    res.setHeader("X-Accel-Buffering", "no");
    res.flushHeaders?.();

    const id = this.nextId++;
    this.clients.push({ id, res });
    // Initial comment to open the stream and force flush on some proxies.
    res.write(`: connected\n\n`);

    if (!this.heartbeat) {
      this.heartbeat = setInterval(() => this.broadcastRaw(`: ping\n\n`), 15_000);
    }
    return id;
  }

  detach(id: number): void {
    this.clients = this.clients.filter((c) => c.id !== id);
    if (this.clients.length === 0 && this.heartbeat) {
      clearInterval(this.heartbeat);
      this.heartbeat = null;
    }
  }

  broadcast(event: string, data: unknown): void {
    const payload = `event: ${event}\ndata: ${JSON.stringify(data)}\n\n`;
    this.broadcastRaw(payload);
  }

  private broadcastRaw(raw: string): void {
    for (const c of this.clients) {
      try {
        c.res.write(raw);
      } catch {
        // Client likely disconnected; drop on next detach.
      }
    }
  }

  clientCount(): number {
    return this.clients.length;
  }
}

export const sseHub = new SseHub();
