import { once } from 'node:events'
import type { Server } from 'node:http'
import express from 'express'
import request from 'supertest'
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest'
import memoryRouter from '../routes/memories.js'

const mocks = vi.hoisted(() => ({
  findMember: vi.fn(),
  createMemory: vi.fn(),
}))

vi.mock('../db.js', () => ({
  prisma: {
    spaceMember: { findUnique: mocks.findMember },
    memory: { create: mocks.createMemory },
  },
  formatMemory: (memory: unknown) => memory,
}))

vi.mock('../middleware/auth.js', () => ({
  authMiddleware: (
    req: express.Request & { user?: { id: string; name: string } },
    _res: express.Response,
    next: express.NextFunction,
  ) => {
    req.user = { id: 'test-user', name: 'Test User' }
    next()
  },
}))

vi.mock('../routes/spaces.js', () => ({ invalidateSpaceCache: vi.fn() }))
vi.mock('../routes/notifications.js', () => ({
  notifySpaceMembers: vi.fn().mockResolvedValue(undefined),
}))

describe('POST /api/spaces/:spaceId/memories date validation', () => {
  let server: Server
  const url = '/api/spaces/test-space/memories'
  const memory = { title: 'A real memory', story: 'A story' }

  beforeAll(async () => {
    const app = express()
    app.use(express.json())
    app.use('/api/spaces', memoryRouter)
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
    mocks.findMember.mockReset().mockResolvedValue({ status: 'active', role: 'owner' })
    mocks.createMemory.mockReset().mockImplementation(async ({ data }) => data)
  })

  it.each([undefined, '', '   '])('rejects a missing or blank date (%j) before accessing the database', async (date) => {
    const response = await request(server).post(url).send({ ...memory, date })
    expect(response.status).toBe(400)
    expect(response.body).toEqual({ error: 'Date is required' })
    expect(mocks.findMember).not.toHaveBeenCalled()
    expect(mocks.createMemory).not.toHaveBeenCalled()
  })

  it.each(['2025-02-29', '20/12/2026', 123])('rejects an invalid date (%j)', async (date) => {
    const response = await request(server).post(url).send({ ...memory, date })
    expect(response.status).toBe(400)
    expect(response.body).toEqual({ error: 'Date must be a valid date in YYYY-MM-DD format' })
    expect(mocks.createMemory).not.toHaveBeenCalled()
  })

  it('creates a memory with a valid calendar date', async () => {
    const date = '2024-02-29'
    const response = await request(server).post(url).send({ ...memory, date })
    expect(response.status).toBe(201)
    expect(mocks.createMemory).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ date }),
    }))
    expect(response.body.date).toBe(date)
  })
})
