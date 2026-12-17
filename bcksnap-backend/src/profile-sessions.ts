
import { DurableObject } from "cloudflare:workers";

interface ProfileSession {
  sessionId: string;
  profileId: string;
  clinicId: string;
  role: string;
  expiresAt: number;
}

interface ProfileLockout {
  failedAttempts: number;
  lockedUntil: number | null;
}

const MAX_FAILED_ATTEMPTS = 5;
const LOCKOUT_DURATION_MS = 15 * 60 * 1000;

export class ProfileSessions extends DurableObject {
  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);

    if (request.method !== "POST") {
      return Response.json(
        { error: "Method not allowed." },
        { status: 405 }
      );
    }

   let data: any;

    try {
      data = await request.json();
    } catch {
      return Response.json(
        { error: "Invalid request body." },
        { status: 400 }
      );
    }

    if (url.pathname === "/activate") {
      return this.activate(data);
    }

    if (url.pathname === "/validate") {
      return this.validate(data);
    }

    if (url.pathname === "/revoke") {
      return this.revoke(data);
    }

     if (url.pathname === "/lockout/check") {
      return this.checkLockout(data);
    }

    if (url.pathname === "/lockout/failure") {
      return this.recordFailure(data);
    }

    if (url.pathname === "/lockout/success") {
      return this.resetLockout(data);
    }

    return Response.json(
      { error: "Not found." },
      { status: 404 }
    );
  }

  private validProfileId(data: any): boolean {
    return (
      typeof data.profileId === "string" &&
      /^[A-Za-z0-9_-]{1,128}$/.test(data.profileId)
    );
  }

  private async checkLockout(data: any): Promise<Response> {
    if (!this.validProfileId(data)) {
      return Response.json(
        { error: "Invalid profile ID." },
        { status: 400 }
      );
    }

    const key = `loginLockout:${data.profileId}`;

    const state = await this.ctx.storage.get<ProfileLockout>(key);

    if (!state) {
      return Response.json({
        locked: false,
        failedAttempts: 0,
      });
    }

    const now = Date.now();

    if (state.lockedUntil && state.lockedUntil > now) {
      return Response.json({
        locked: true,
        remainingSeconds: Math.ceil(
          (state.lockedUntil - now) / 1000
        ),
      });
    }

    if (state.lockedUntil && state.lockedUntil <= now) {
      await this.ctx.storage.delete(key);

      return Response.json({
        locked: false,
        failedAttempts: 0,
      });
    }

    return Response.json({
      locked: false,
      failedAttempts: state.failedAttempts,
    });
  }

  private async recordFailure(data: any): Promise<Response> {
    if (!this.validProfileId(data)) {
      return Response.json(
        { error: "Invalid profile ID." },
        { status: 400 }
      );
    }

    const key = `loginLockout:${data.profileId}`;

    const now = Date.now();

    const current =
      await this.ctx.storage.get<ProfileLockout>(key);

    if (current?.lockedUntil && current.lockedUntil > now) {
      return Response.json({
        locked: true,
        remainingSeconds: Math.ceil(
          (current.lockedUntil - now) / 1000
        ),
      });
    }

    const failedAttempts =
      (current?.failedAttempts ?? 0) + 1;

    if (failedAttempts >= MAX_FAILED_ATTEMPTS) {
      const lockedUntil = now + LOCKOUT_DURATION_MS;

      await this.ctx.storage.put(key, {
        failedAttempts: MAX_FAILED_ATTEMPTS,
        lockedUntil,
      } satisfies ProfileLockout);

      return Response.json({
        locked: true,
        failedAttempts: MAX_FAILED_ATTEMPTS,
        remainingSeconds: LOCKOUT_DURATION_MS / 1000,
      });
    }

    await this.ctx.storage.put(key, {
      failedAttempts,
      lockedUntil: null,
    } satisfies ProfileLockout);

    return Response.json({
      locked: false,
      failedAttempts,
      remainingAttempts:
        MAX_FAILED_ATTEMPTS - failedAttempts,
    });
  }

  private async resetLockout(data: any): Promise<Response> {
    if (!this.validProfileId(data)) {
      return Response.json(
        { error: "Invalid profile ID." },
        { status: 400 }
      );
    }

    await this.ctx.storage.delete(
      `loginLockout:${data.profileId}`
    );

    return Response.json({ success: true });
  }

  private async activate(
    data: Partial<ProfileSession>
      ): Promise<Response> {
    if (
      typeof data.sessionId !== "string" ||
      !data.sessionId ||
      typeof data.profileId !== "string" ||
      !data.profileId ||
      typeof data.clinicId !== "string" ||
      !data.clinicId ||
      !["doctor", "receptionist", "pt"].includes(
        data.role ?? ""
      ) ||
      typeof data.expiresAt !== "number" ||
      !Number.isFinite(data.expiresAt) ||
      data.expiresAt <= Date.now() ||
      data.expiresAt > Date.now() + 8 * 60 * 60 * 1000 + 60000
    ) {
      return Response.json(
        { error: "Invalid profile session." },
        { status: 400 }
      );
    }

    const session: ProfileSession = {
      sessionId: data.sessionId,
      profileId: data.profileId,
      clinicId: data.clinicId,
      role: data.role!,
      expiresAt: data.expiresAt,
    };

    await this.ctx.storage.put("activeSession", session);

    return Response.json({ success: true });
  }
  
  private async validate(
    data: Partial<ProfileSession>
      ): Promise<Response> {
    const activeSession =
      await this.ctx.storage.get<ProfileSession>("activeSession");

    if (
      !activeSession ||
      typeof data.sessionId !== "string" ||
      typeof data.profileId !== "string" ||
      typeof data.clinicId !== "string" ||
      !["doctor", "receptionist", "pt"].includes(
        data.role ?? ""
      ) ||
      activeSession.sessionId !== data.sessionId ||
      activeSession.profileId !== data.profileId ||
      activeSession.clinicId !== data.clinicId ||
      activeSession.role !== data.role ||
      activeSession.expiresAt <= Date.now()
    ) {
      return Response.json(
        { active: false },
        { status: 401 }
      );
    }

    return Response.json({ active: true });
  }

  private async revoke(
    data: Partial<ProfileSession>
  ): Promise<Response> {
    if (
      typeof data.sessionId !== "string" ||
      !data.sessionId
    ) {
      return Response.json(
        { error: "Invalid session ID." },
        { status: 400 }
      );
    }

    const activeSession =
      await this.ctx.storage.get<ProfileSession>("activeSession");

    if (
      activeSession &&
      data.sessionId === activeSession.sessionId
    ) {
      await this.ctx.storage.delete("activeSession");
    }

    return Response.json({ success: true });
  }
}
