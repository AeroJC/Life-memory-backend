import { Router } from 'express'
import { prisma } from '../db.js'

const router = Router()

router.get('/', async (_req, res) => {
  res.set('Cache-Control', 'no-store')
  try {
    await prisma.$queryRaw`SELECT 1`
    res.json({ status: 'ok', db: 'connected', timestamp: new Date().toISOString() })
  } catch {
    res.status(503).json({ status: 'error', db: 'disconnected', timestamp: new Date().toISOString() })
  }
})

export default router
