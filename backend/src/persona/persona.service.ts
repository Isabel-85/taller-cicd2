import { Injectable, NotFoundException } from '@nestjs/common';
import { CreatePersonaDto } from './dto/create-persona.dto';
import { UpdatePersonaDto } from './dto/update-persona.dto';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm'; 
import { Persona } from './entities/persona.entity';


@Injectable()
export class PersonaService {
  constructor(
    @InjectRepository(Persona)
    private readonly personaRepository: Repository<Persona>,
  ) {}
 
  // CREATE: registrar una persona
  async create(createPersonaDto: CreatePersonaDto): Promise<Persona> {
    const persona = this.personaRepository.create(createPersonaDto);
    return await this.personaRepository.save(persona);
  }
 
  // READ: consultar todas las personas
  async findAll(): Promise<Persona[ ]> {
    return await this.personaRepository.find();
  }
 
  // READ: consultar una persona por ID
  async findOne(id: string): Promise<Persona> {
    const persona = await this.personaRepository.findOneBy({
      id_persona: id,
    });
 
    if (!persona) {
      throw new NotFoundException('Persona no encontrada');
    }
    return persona;
  }
 
  // UPDATE: actualizar una persona
  async update( id: string,   updatePersonaDto: UpdatePersonaDto,): Promise<Persona> {
    const persona = await this.findOne(id);
    Object.assign(persona, updatePersonaDto);
    return await this.personaRepository.save(persona);
  }
 
  // DELETE: eliminar una persona
  async remove(id: string): Promise<void> {
    const persona = await this.findOne(id);
    await this.personaRepository.remove(persona);
  }
}

