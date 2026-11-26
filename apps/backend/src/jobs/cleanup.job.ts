import fs from 'node:fs/promises';
import path from 'node:path';
import { Queue, Worker } from 'bullmq';
import Redis from 'ioredis';
import { config } from '../config/index.js';

const CLEANUP_AGE_MS = 24 * 60 * 60 * 1000; // 24 hours

const connection = new Redis(process.env.REDIS_URL || 'redis://localhost:6379', {
  maxRetriesPerRequest: null,
});

// biome-ignore lint/suspicious/noExplicitAny: BullMQ Connection Types
export const cleanupQueue = new Queue('cleanup', { connection: connection as any });

async function cleanDirectory(directory: string) {
  try {
    try {
      await fs.access(directory);
    } catch {
      return;
    }

    const files = await fs.readdir(directory);
    const now = Date.now();
    let deletedCount = 0;

    for (const file of files) {
      if (file === '.gitkeep') continue;

      const filePath = path.join(directory, file);
      try {
        const stats = await fs.stat(filePath);
        if (now - stats.mtimeMs > CLEANUP_AGE_MS) {
          await fs.unlink(filePath);
          deletedCount++;
        }
      } catch (err) {
        console.error(`Error processing file ${filePath}:`, err);
      }
    }

    if (deletedCount > 0) {
    }
  } catch (err) {
    console.error(`[Cleanup] Error cleaning directory ${directory}:`, err);
  }
}

const worker = new Worker(
  'cleanup',
  async (_job) => {
    await cleanDirectory(config.storage.tempDir);

    const salarySlipsDir = path.join(process.cwd(), 'output/salary-slips');
    await cleanDirectory(salarySlipsDir);
  },
  // biome-ignore lint/suspicious/noExplicitAny: BullMQ connection types
  { connection: connection as any },
);

worker.on('failed', (_job, err) => {
  console.error('[Cleanup] Job failed:', err);
});

export async function startCleanupJob() {
  await cleanupQueue.add(
    'daily-cleanup',
    {},
    {
      repeat: {
        pattern: '0 0 * * *',
      },
      jobId: 'daily-cleanup-job',
    },
  );
}
