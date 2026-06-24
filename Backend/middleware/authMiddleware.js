import jwt from "jsonwebtoken";

export function verifyToken(req, res, next) {
  const authHeader = req.headers.authorization;

  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return res.status(401).json({ message: "No token provided." });
  }

  const token = authHeader.split(" ")[1];

  try {
    const decoded = jwt.verify(token, "mysecretkey_saisa_123");
    req.user = decoded; // Store user details for next routes
    next();
  } catch (err) {
    return res.status(401).json({ message: "Invalid token." });
  }
}
