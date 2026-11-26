export const config = {
  port: Number(process.env.PORT) || 3003,
  host: process.env.HOST || '0.0.0.0',
  cors: {
    origin: process.env.CORS_ORIGIN ? process.env.CORS_ORIGIN.split(',') : true,
    credentials: true,
  },
  upload: {
    maxFileSize: 50 * 1024 * 1024, // 50MB
    allowedMimeTypes: ['application/pdf'],
  },
  storage: {
    tempDir: './temp',
    outputDir: './output',
  },
};
