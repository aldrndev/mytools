FROM node:20-slim

ENV PNPM_HOME="/pnpm"
ENV PATH="$PNPM_HOME:$PATH"
RUN corepack enable

WORKDIR /app

# Copy all files (respecting .dockerignore)
COPY . .

# Install dependencies and generate prisma client
RUN pnpm install && \
    pnpm --filter @pdf-editor/database generate

EXPOSE 3001

# Run in dev mode
CMD ["pnpm", "--filter", "@pdf-editor/backend", "dev"]
