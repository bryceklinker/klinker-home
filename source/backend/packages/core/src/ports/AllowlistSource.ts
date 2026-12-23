export interface AllowlistSource {
  isAllowed(email: string): Promise<boolean>;
}
