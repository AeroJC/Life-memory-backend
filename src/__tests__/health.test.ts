import { once } from 'node:events'
import type { Server } from 'node:http'
import express from 'express'
import request from 'supertest'
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest'
import { prisma } from '../db.js'
import healthRoutes from '../routes/health.js'

describe('GET /api/health', () => {
  let server: Server

  beforeAll(async () => {
    const app = express()
    app.use('/api/health', healthRoutes)
    server = app.listen(0, '127.0.0.1')
    await once(server, 'listening')
  })

  afterAll(async () => {
    if (server?.listening) {
      await new Promise<void>((resolve, reject) => {
        server.close(err => err ? reject(err) : resolve())
      })
    }
  })

  beforeEach(() => {
    vi.mocked(prisma.$queryRaw).mockReset()
  })

  it('returns 200 when the database query succeeds', async () => {
    vi.mocked(prisma.$queryRaw).mockResolvedValue([{ '?column?': 1 }])

    const result = await request(server).get('/api/health').expect(200)

    expect(result.body).toMatchObject({ status: 'ok', db: 'connected' })
    expect(result.headers['cache-control']).toBe('no-store')
    expect(vi.mocked(prisma.$queryRaw)).toHaveBeenCalledOnce()
  })

  it('returns 503 without leaking database details when the query fails', async () => {
    vi.mocked(prisma.$queryRaw).mockRejectedValue(new Error('Database connection details'))

    const result = await request(server).get('/api/health').expect(503)

    expect(result.body).toMatchObject({ status: 'error', db: 'disconnected' })
    expect(result.text).not.toContain('Database connection details')
    expect(result.headers['cache-control']).toBe('no-store')
  })
})
