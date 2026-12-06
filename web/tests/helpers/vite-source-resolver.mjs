import { existsSync } from 'node:fs';
import { registerHooks } from 'node:module';

export function registerViteSourceResolver(sourceRoot) {
  registerHooks({
    resolve(specifier, context, nextResolve) {
      if (specifier.startsWith('.') && context.parentURL?.startsWith(sourceRoot.href)
        && !/\.[a-z]+$/i.test(specifier)) {
        for (const suffix of ['.ts', '/index.ts']) {
          const candidate = new URL(specifier + suffix, context.parentURL);
          if (existsSync(candidate)) return nextResolve(candidate.href, context);
        }
      }
      return nextResolve(specifier, context);
    },
  });
}
